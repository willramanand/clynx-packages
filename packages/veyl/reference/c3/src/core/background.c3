// Original C3 adaptation of GPUI BackgroundExecutor's CPU-work/main-thread handoff.
// Source identities and differences: docs/port-map.md. No Rust Send/Arc claim.
module gpui;
import std::thread, platform::wake @public;
import platform, ownership;
excuse { STALE_BACKGROUND, BACKGROUND_STOPPING, BACKGROUND_NO_RESULT }
struct BackgroundToken { ulong app, engine, generation, poll; uint slot, thread; }
alias BackgroundRunFn = fn void?(void* capture, BackgroundToken context);
alias BackgroundPollFn = fn TaskPoll?(void* capture, BackgroundToken context);
struct BackgroundJob @private
{
    BackgroundEngine* engine;
    DedicatedState* session;
    void* capture;
    void* input;
    void* output;
    DropFn drop_input, drop_output;
    BackgroundRunFn run;
    BackgroundPollFn poll;
    typeid input_type, result_type;
    ulong generation, poll_generation;
    uint slot, worker;
    BackgroundPriority priority;
    bool claimed;
    bool running, queued, wake_requested, done, cancelled, has_output, receiver, notified, input_busy;
    fault error;
    ulong timer_deadline, timer_order;
    bool timer_waiting;
    fault timer_error;
    Waker target; // Main-thread metadata: worker entry never reads this field.
}
struct BackgroundEngine @private
{
    App* app; // Main-thread cleanup only, never accessed by worker callbacks.
    ulong app_identity, identity;
    ulong directory_generation;
    uint directory;
    uint thread;
    thread::Mutex mx;
    thread::ThreadPool pool;
    bool pool_prepared;
    uint drainers;
    thread::ConditionVariable ready_changed;
    BackgroundReadyState ready;
    thread::Thread timer_thread;
    thread::ConditionVariable timer_changed;
    Clock timer_clock;
    ulong timer_last, timer_order;
    bool timer_started, timer_clock_started;
    fault timer_fault;
    wake::Signal signal;
    BackgroundJob*[LIMIT] jobs;
    ulong[LIMIT] generations;
    DedicatedState*[DEDICATED_LIMIT] sessions;
    ulong[DEDICATED_LIMIT] session_generations;
    DedicatedLease[LIMIT] dedicated_leases;
    uint live_dedicated_leases;
    HandoffRegistry* handoffs;
    bool stopping;
}
tlocal BackgroundJob* current_background @private;

fn void? prepare_background_pool(BackgroundEngine* engine) @private
{
    if (engine.pool_prepared) return;
    engine.pool.mx.lock()!!;
    bool stopped = engine.pool.state != thread::ThreadPoolState.RUNNING;
    engine.pool.mx.unlock();
    if (stopped) return thread::POOL_SHUTDOWN~;
    // Lazy stdlib submission may signal one idle worker for several queued
    // jobs before that worker wakes. Start the configured width once so an
    // independent accepted job cannot remain behind a blocked first worker.
    engine.pool.prewarm(2)!;
    while (engine.drainers < 2)
    {
        engine.pool.try_add_task(&drain_background, engine)!; engine.drainers++;
    }
    engine.pool_prepared = true;
}

fn BackgroundEngine*? background_engine(App* app) @private
{
    validate_app(app)!;
    if (app.global_mutating) return GLOBAL_BUSY~;
    if (app.background) return app.background;
    if (app.background_identity == ulong::max) return GENERATION_EXHAUSTED~;
    BackgroundEngine* engine = mem::new(BackgroundEngine); defer catch mem::free(engine);
    engine.mx.init()!; defer catch engine.mx.destroy();
    engine.ready_changed.init()!; defer catch engine.ready_changed.destroy()!!;
    engine.timer_changed.init()!; defer catch engine.timer_changed.destroy()!!;
    engine.timer_clock = &background_clock;
    engine.signal = wake::open()!; defer catch engine.signal.close();
    engine.pool.init(mem, 2, LIMIT)!;
    defer catch engine.pool.destroy();
    engine.app = app; engine.app_identity = app.identity; engine.identity = ++app.background_identity;
    engine.thread = app.thread;
    register_background_engine(engine)!;
    app.background = engine; return engine;
}
fn BackgroundJob*? background_scope(BackgroundToken token) @private
{
    // TLS is checked before any saved pointer is dereferenced: escaped contexts
    // cannot reach a freed engine, even after shutdown/restart or slot reuse.
    if (token.thread != platform::thread_id()) return WRONG_THREAD~;
    BackgroundJob* job = current_background;
    if (!job || token.app != job.engine.app_identity || token.engine != job.engine.identity ||
        token.slot != job.slot || token.generation != job.generation || token.poll != job.poll_generation) return STALE_BACKGROUND~;
    return job;
}
fn BackgroundJob*? background_access(BackgroundToken token, typeid input_type, typeid result_type) @private
{
    BackgroundJob* job = background_scope(token)!;
    if (job.input_type != input_type || job.result_type != result_type) return STALE_BACKGROUND~;
    return job;
}
fn void background_worker(void* value) @private
{
    BackgroundJob* job = value; BackgroundEngine* engine = job.engine;
    engine.mx.lock()!!;
    job.worker = platform::thread_id(); job.running = true; job.queued = false; job.claimed = false; job.wake_requested = false;
    bool skip = job.cancelled;
    fault error;
    if (job.timer_error) error = job.timer_error;
    if (job.poll_generation == ulong::max) { error = GENERATION_EXHAUSTED; }
    else { job.poll_generation++; }
    BackgroundToken token = {engine.app_identity, engine.identity, job.generation, job.poll_generation, job.slot, job.worker};
    engine.mx.unlock();
    TaskPoll result = TaskPoll.READY;
    current_background = job;
    if (!skip && !error)
    {
        if (job.poll)
        {
            TaskPoll? polled = job.poll(job.capture, token);
            if (catch err = polled) { error = err; }
            else { result = polled; }
            if (!error && ((result != TaskPoll.PENDING && result != TaskPoll.READY) || job.has_output != (result == TaskPoll.READY))) error = INVALID_POLL;
        }
        else
        {
            if (catch err = job.run(job.capture, token)) error = err;
            if (!error && !job.has_output) error = BACKGROUND_NO_RESULT;
        }
    }
    current_background = null;
    engine.mx.lock()!!;
    if (job.timer_error) error = job.timer_error;
    job.error = error; job.running = false;
    job.done = job.cancelled || error || result == TaskPoll.READY;
    if (!job.done && job.wake_requested)
    {
        if (catch err = enqueue_background(job)) { job.error = err; job.done = true; }
    }
    // Completion publication and signal reset share mx. A completion can never
    // land between the pump's scan and reset and disappear without a wake.
    if (job.done) { background_timer_clear(job); engine.signal.set()!!; }
    engine.mx.unlock();
    // No further job/engine access: the app may collect this record immediately.
}
fn void collect_background(BackgroundEngine* engine) @private
{
    BackgroundJob*[LIMIT] garbage; uint count = 0;
    engine.mx.lock()!!;
    foreach (index, job : engine.jobs)
    {
        if (!job || !job.done || job.receiver) continue;
        garbage[count++] = job; engine.jobs[index] = null;
    }
    engine.mx.unlock();
    bool previous = engine.app.global_mutating; engine.app.global_mutating = true;
    defer engine.app.global_mutating = previous;
    foreach (job : garbage[:count])
    {
        DedicatedState* session = job.session;
        job.drop_input(job.capture);
        if (job.has_output) { job.drop_output(job.output); }
        else { mem::free(job.output); }
        mem::free(job);
        if (session) { session.jobs--; reclaim_dedicated(session); }
    }
}
fn void release_background(void* value) @private
{
    BackgroundJob* job = value; BackgroundEngine* engine = job.engine;
    engine.mx.lock()!!;
    job.cancelled = true; job.receiver = false;
    background_timer_clear(job);
    if (!job.running && !job.queued) job.done = true;
    engine.mx.unlock();
    collect_background(engine);
}
fn void? pump_background(App* app) @private
{
    if (!app.background) return;
    BackgroundEngine* engine = app.background;
    {
        engine.mx.lock()!!; defer engine.mx.unlock();
        // All sources sharing this manual event notify before its locked reset.
        foreach (job : engine.jobs)
        {
            if (!job || !job.done || !job.receiver || job.notified) continue;
            (void)wake_task(job.target, true)!; job.notified = true;
        }
        notify_handoffs(engine)!;
        engine.signal.reset()!;
    }
    collect_handoff_deliveries(engine);
}
fn bool? App.wait_background(&self, uint milliseconds = uint::max)
{
    validate_app(self)!;
    if (self.global_mutating) return GLOBAL_BUSY~;
    if (self.flushing) return REENTRANT_FLUSH~;
    if (self.active_scopes) return BORROW_CONFLICT~;
    if (!self.background) return false;
    return self.background.signal.wait(milliseconds);
}
fn void? App.shutdown_background(&self)
{
    validate_app(self)!;
    if (self.global_mutating) return GLOBAL_BUSY~;
    if (self.flushing) return REENTRANT_FLUSH~;
    if (self.active_scopes) return BORROW_CONFLICT~;
    BackgroundEngine* engine = self.background; if (!engine) return;
    if (engine.live_dedicated_leases) return ownership::OWNERS_REMAIN~;
    if (has_sender_owners(engine)) return ownership::OWNERS_REMAIN~;
    shutdown_handoffs(engine);
    foreach (session : engine.sessions) { if (session) { stop_dedicated(session); reclaim_dedicated(session); } }
    stop_background_engine(engine);
    Waker[LIMIT] targets; uint count = 0;
    foreach (job : engine.jobs)
    {
        if (!job) continue;
        job.cancelled = true;
        background_timer_clear(job);
        if (!job.running && !job.queued) job.done = true;
        if (job.receiver) targets[count++] = job.target;
    }
    engine.timer_changed.signal()!!;
    engine.ready_changed.broadcast()!!;
    engine.mx.unlock();
    foreach (target : targets[:count])
    {
        if (try slot = waker_slot(target)) cancel_task(self, target.slot - 1);
    }
    // Process queued entries so each records completion; destroy_now would
    // discard their callbacks and strand transferred payload ownership.
    if (engine.timer_started) (void)engine.timer_thread.join()!!;
    engine.pool.destroy();
    collect_background(engine);
    if (engine.handoffs) { mem::free(engine.handoffs); engine.handoffs = null; }
    engine.signal.close(); engine.timer_changed.destroy()!!; engine.ready_changed.destroy()!!; engine.mx.destroy(); mem::free(engine); self.background = null;
}
