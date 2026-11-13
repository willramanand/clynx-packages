// AsyncApp and executor queries adapted from pinned GPUI
// app/async_context.rs, app.rs and executor.rs,
// f0d896f2c18a543335eb155f729d36b624695591. Zed Industries, Apache-2.0.
// Checked weak directory, explicit upgrade and thread rules are original C3.
module gpui;
import std::thread, std::os, platform;
excuse { IDLE_TIME_UNMETERED }

// Pinned uses one Priority enum for background and foreground spawns.
alias Priority = BackgroundPriority;

// Weak App handle (pinned AsyncApp holds Weak<AppCell>). Plain copyable value:
// no retain, no ownership. Every use upgrades through a process-lifetime
// directory: a closed App yields APP_CLOSED. Freeing an App without close is
// undetected (its directory entry keeps the stale pointer); App.init scrubs
// entries for reused storage and upgrade rechecks identity. Upgrade succeeds
// only on the App's owning thread; worker threads get WRONG_THREAD and must
// hop back through a foreground task (no Send claim).
struct AsyncApp { ulong generation; uint slot; }
struct AsyncAppEntry @private { App* app; ulong identity, generation; uint thread; }
struct AsyncAppDirectory @private
{
    thread::Mutex mx;
    AsyncAppEntry[LIMIT] entries;
    fault error;
}
AsyncAppDirectory async_app_directory @private;
thread::OnceFlag async_app_directory_once @private;
fn void init_async_app_directory() @private
{
    if (catch err = async_app_directory.mx.init()) async_app_directory.error = err;
}
fn void? lock_async_app_directory() @private
{
    async_app_directory_once.call(&init_async_app_directory);
    if (async_app_directory.error) return async_app_directory.error~;
    async_app_directory.mx.lock()!!;
}

// Pinned App::to_async (app.rs:2372). Registers the App once; App.close
// removes it. Fallible only for a closed App or a full directory.
fn AsyncApp? App.to_async(&self)
{
    validate_app(self)!;
    lock_async_app_directory()!; defer async_app_directory.mx.unlock();
    uint free = LIMIT; bool exhausted = false;
    foreach (i, &entry : async_app_directory.entries)
    {
        if (entry.app == self && entry.identity == self.identity) return {entry.generation, (uint)i + 1};
        if (entry.app || free != LIMIT) continue;
        if (entry.generation == ulong::max) { exhausted = true; continue; }
        free = (uint)i;
    }
    if (free == LIMIT) return exhausted ? GENERATION_EXHAUSTED~ : CAPACITY~;
    AsyncAppEntry* entry = &async_app_directory.entries[free];
    entry.generation++; entry.app = self; entry.identity = self.identity; entry.thread = self.thread;
    return {entry.generation, free + 1};
}
// App.init on storage that held an App freed without close.
fn void scrub_async_app(App* app) @private
{
    if (catch lock_async_app_directory()) return;
    defer async_app_directory.mx.unlock();
    foreach (&entry : async_app_directory.entries)
    {
        if (entry.app == app) { entry.app = null; entry.identity = 0; entry.thread = 0; }
    }
}
fn void release_async_app(App* app) @private
{
    if (catch lock_async_app_directory()) return;
    defer async_app_directory.mx.unlock();
    foreach (&entry : async_app_directory.entries)
    {
        if (entry.app == app && entry.identity == app.identity) { entry.app = null; entry.identity = 0; entry.thread = 0; }
    }
}
// Checked upgrade. Also makes AsyncApp a context origin (context_origin_app).
fn App*? AsyncApp.app(self)
{
    if (!self.slot || self.slot > LIMIT || !self.generation) return APP_CLOSED~;
    App* app; ulong identity;
    {
        lock_async_app_directory()!; defer async_app_directory.mx.unlock();
        AsyncAppEntry entry = async_app_directory.entries[self.slot - 1];
        if (!entry.app || entry.generation != self.generation) return APP_CLOSED~;
        if (entry.thread != platform::thread_id()) return WRONG_THREAD~;
        app = entry.app; identity = entry.identity;
    }
    validate_app(app)!;
    if (app.identity != identity) return APP_CLOSED~;
    return app;
}
// Pinned AsyncApp::update (async_context.rs:176). The body runs inside the
// current flush or App-thread turn; effects are delivered by the next flush.
macro void? AsyncApp.@update(self; @body(App* app))
{
    App* checked = self.app()!;
    @body(checked);
}
// Pinned AsyncApp::refresh (async_context.rs:150): schedule every window redraw.
fn void? AsyncApp.refresh(self) { self.app()!.invalidate()!; }

// Pinned BackgroundExecutor::num_cpus (executor.rs:278): logical CPUs, >= 1.
fn usz num_cpus() { int count = std::os::num_cpu(); return count < 1 ? 1 : (usz)count; }
fn usz? App.num_cpus(&self) { validate_app(self)!; return num_cpus(); }
// Pinned ForegroundExecutor::idle_time_remaining (executor.rs:435) returns the
// dispatcher's value. Windows keeps the default None (platform.rs:1516), so
// idle time is unmetered here: callers fall back to their own budget.
fn ulong? App.idle_time_remaining(&self) { validate_app(self)!; return IDLE_TIME_UNMETERED~; }
