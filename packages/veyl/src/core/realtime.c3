// BackgroundExecutor::spawn_with_priority(Priority::RealtimeAudio) adapted from
// pinned GPUI executor.rs:132-145 and gpui_windows dispatcher.rs:151-163,
// f0d896f2c18a543335eb155f729d36b624695591. Zed Industries, Apache-2.0.
// Explicit join/stop handle and C3 callback shape are original.
module gpui;
import std::thread, std::atomic, platform;
excuse { REALTIME_STOPPED }

// A dedicated OS thread at THREAD_PRIORITY_TIME_CRITICAL on Windows; the
// portable backend runs it at normal priority. The callback must not touch any
// App, entity or window: no App handle is passed and AsyncApp upgrades fail
// off the App thread. `user` ownership and synchronization stay with the
// caller until join returns. No Send claim.
alias RealtimeFn = fn void(RealtimeContext context);
struct RealtimeState @private
{
    thread::Thread thread;
    RealtimeFn run;
    void* user;
    Atomic{bool} stop;
    bool elevated;
}
struct RealtimeContext { RealtimeState* state; }
struct RealtimeThread { RealtimeState* state; }

fn int realtime_main(void* value) @private
{
    RealtimeState* state = value;
    state.elevated = platform::elevate_current_thread_realtime();
    state.run({state});
    return 0;
}
fn RealtimeThread? spawn_realtime(RealtimeFn run, void* user = null)
{
    if (!run) return INVALID_CALLBACK~;
    RealtimeState* state = mem::new(RealtimeState);
    state.run = run; state.user = user;
    if (catch err = state.thread.create(&realtime_main, state)) { mem::free(state); return err~; }
    return {state};
}
fn void* RealtimeContext.user(self) => self.state.user;
// Cooperative stop request; the callback polls this and returns.
fn bool RealtimeContext.stopping(self) => self.state.stop.load();
// Whether the OS accepted the realtime priority for this thread.
fn bool RealtimeContext.elevated(self) => self.state.elevated;
fn void? RealtimeThread.request_stop(self)
{
    if (!self.state) return REALTIME_STOPPED~;
    self.state.stop.store(true);
}
// Requests stop, waits for the callback to return and frees the thread state.
// Returns whether the thread ran elevated.
fn bool? RealtimeThread.join(&self)
{
    if (!self.state) return REALTIME_STOPPED~;
    RealtimeState* state = self.state; *self = {};
    state.stop.store(true);
    (void)state.thread.join()!!;
    bool elevated = state.elevated;
    mem::free(state);
    return elevated;
}
