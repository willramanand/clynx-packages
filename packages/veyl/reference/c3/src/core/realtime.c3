// BackgroundExecutor::spawn_with_priority(Priority::RealtimeAudio) adapted from
// pinned GPUI executor.rs:132-145 and gpui_windows dispatcher.rs:151-163,
// f0d896f2c18a543335eb155f729d36b624695591. Zed Industries, Apache-2.0.
// Checked join/stop handle, directory and C3 callback shape are original.
module gpui;
import std::thread, std::atomic, platform;
excuse { REALTIME_STOPPED, REALTIME_SELF_JOIN, REALTIME_LIMIT }

// A dedicated OS thread at THREAD_PRIORITY_TIME_CRITICAL on Windows; the
// portable backend runs it at normal priority. The callback must not touch any
// App, entity or window: no App handle is passed and AsyncApp upgrades fail
// off the App thread. `user` ownership and synchronization stay with the
// caller until join returns. No Send claim.
//
// RealtimeThread is a plain copyable value checked through a process-lifetime
// directory (slot + generation under a mutex): once any copy joins, every copy
// gets REALTIME_STOPPED and the state is never touched again. A thread that is
// never joined keeps its directory slot and state and runs until process exit;
// nothing joins it on App close.
alias RealtimeFn = fn void(RealtimeContext context);
const uint REALTIME_THREAD_LIMIT = 16;
struct RealtimeState @private
{
    thread::Thread thread;
    RealtimeFn run;
    void* user;
    Atomic{bool} stop;
    Atomic{uint} thread_id;
    bool elevated;
    ulong generation;
    uint slot;
}
struct RealtimeEntry @private { RealtimeState* state; ulong generation; bool joining; }
struct RealtimeDirectory @private
{
    thread::Mutex mx;
    RealtimeEntry[REALTIME_THREAD_LIMIT] entries;
    fault error;
}
RealtimeDirectory realtime_directory @private;
thread::OnceFlag realtime_directory_once @private;
fn void init_realtime_directory() @private
{
    if (catch err = realtime_directory.mx.init()) realtime_directory.error = err;
}
fn void? lock_realtime_directory() @private
{
    realtime_directory_once.call(&init_realtime_directory);
    if (realtime_directory.error) return realtime_directory.error~;
    realtime_directory.mx.lock()!!;
}
struct RealtimeContext { RealtimeState* state; }
struct RealtimeThread { ulong generation; uint slot; }

fn int realtime_main(void* value) @private
{
    RealtimeState* state = value;
    state.thread_id.store(platform::thread_id());
    state.elevated = platform::elevate_current_thread_realtime();
    state.run({state});
    return 0;
}
// Live entry for a handle; caller holds the directory lock.
fn RealtimeEntry*? realtime_entry(RealtimeThread handle) @private
{
    if (!handle.slot || handle.slot > REALTIME_THREAD_LIMIT || !handle.generation) return REALTIME_STOPPED~;
    RealtimeEntry* entry = &realtime_directory.entries[handle.slot - 1];
    if (!entry.state || entry.joining || entry.generation != handle.generation) return REALTIME_STOPPED~;
    return entry;
}
fn RealtimeThread? spawn_realtime(RealtimeFn run, void* user = null)
{
    if (!run) return INVALID_CALLBACK~;
    RealtimeThread handle;
    {
        lock_realtime_directory()!; defer realtime_directory.mx.unlock();
        uint free;
        foreach (index, &entry : realtime_directory.entries)
        {
            if (!entry.state && !entry.joining && entry.generation != ulong::max) { free = (uint)index + 1; break; }
        }
        if (!free) return REALTIME_LIMIT~;
        RealtimeEntry* entry = &realtime_directory.entries[free - 1];
        RealtimeState* state = mem::new(RealtimeState);
        state.run = run; state.user = user; state.slot = free; state.generation = ++entry.generation;
        entry.state = state;
        if (catch err = state.thread.create(&realtime_main, state))
        {
            entry.state = null; mem::free(state); return err~;
        }
        // Built under the lock: once unlocked, any copy may join and free state.
        handle = {state.generation, state.slot};
    }
    return handle;
}
fn void* RealtimeContext.user(self) => self.state.user;
// Cooperative stop request; the callback polls this and returns.
fn bool RealtimeContext.stopping(self) => self.state.stop.load();
// Whether the OS accepted the realtime priority for this thread.
fn bool RealtimeContext.elevated(self) => self.state.elevated;
// Handle to the running thread (joining it from here is REALTIME_SELF_JOIN).
fn RealtimeThread RealtimeContext.thread(self) => {self.state.generation, self.state.slot};
// Safe from any thread; a joined or stale handle yields REALTIME_STOPPED.
fn void? RealtimeThread.request_stop(self)
{
    lock_realtime_directory()!; defer realtime_directory.mx.unlock();
    realtime_entry(self)!.state.stop.store(true);
}
// Requests stop, waits for the callback to return and frees the thread state.
// Returns whether the thread ran elevated. Exactly one join succeeds across all
// copies; others (and concurrent stops) get REALTIME_STOPPED. Joining from the
// realtime thread itself is rejected with REALTIME_SELF_JOIN.
fn bool? RealtimeThread.join(self)
{
    RealtimeEntry* entry; RealtimeState* state;
    {
        lock_realtime_directory()!; defer realtime_directory.mx.unlock();
        entry = realtime_entry(self)!; state = entry.state;
        if (state.thread_id.load() == platform::thread_id()) return REALTIME_SELF_JOIN~;
        entry.joining = true;
        state.stop.store(true);
    }
    (void)state.thread.join()!!;
    bool elevated = state.elevated;
    {
        lock_realtime_directory()!!; defer realtime_directory.mx.unlock();
        entry.state = null; entry.joining = false;
    }
    mem::free(state);
    return elevated;
}
