// Original C3 adaptation of pinned scheduler DedicatedExecutor thread affinity.
// Explicit main-thread leases; no Rust Send/Arc/Drop or realtime guarantee.
module gpui;
import std::thread, platform;
import std::core::mem::allocators;
excuse { STALE_DEDICATED, DEDICATED_CLOSED }
const DEDICATED_LIMIT = 8;
struct Dedicated { App* app; ulong app_identity, engine_identity, generation; uint lease; }
enum DedicatedPhase : uint { STARTING, RUNNING, STOPPING, CLOSED }
struct DedicatedStatus { DedicatedPhase phase; uint thread, owners, jobs; }
struct DedicatedLease @private { ulong generation; uint slot; bool active; }
struct DedicatedState @private
{
    BackgroundEngine* engine;
    thread::Thread native_thread;
    thread::ConditionVariable changed;
    BackgroundLane ready;
    ulong generation;
    uint slot, owners, jobs, worker;
    bool stopping, joined, closing;
    SessionSetup setup;
    bool init_complete, initializing, local_present, local_busy;
    fault init_error;
}
fn DedicatedState*? dedicated_slot(Dedicated handle) @private
{
    validate_app(handle.app)!;
    BackgroundEngine* engine = handle.app.background;
    if (handle.app_identity != handle.app.identity || !engine || handle.engine_identity != engine.identity ||
        !handle.lease || handle.lease > LIMIT) return STALE_DEDICATED~;
    DedicatedLease* lease = &engine.dedicated_leases[handle.lease - 1];
    if (!lease.active || lease.generation != handle.generation || !handle.generation || lease.slot >= DEDICATED_LIMIT) return STALE_DEDICATED~;
    DedicatedState* session = engine.sessions[lease.slot];
    if (!session) return STALE_DEDICATED~; return session;
}
fn void reclaim_dedicated(DedicatedState* session) @private
{
    if (session.owners || session.jobs || !session.joined || session.closing) return;
    session.engine.sessions[session.slot] = null;
    if (session.setup.drop_capture)
    {
        App* app = session.engine.app; bool previous = app.global_mutating; app.global_mutating = true;
        defer app.global_mutating = previous;
        session.setup.drop_capture(session.setup.capture);
    }
    session.changed.destroy()!!; mem::free(session);
}
fn BackgroundJob*? claim_dedicated(DedicatedState* session) @private
{
    BackgroundLane* ready = &session.ready;
    if (!ready.count || ready.count > LIMIT || ready.start >= LIMIT) return INVALID_BACKGROUND_QUEUE~;
    BackgroundReady entry = ready.entries[ready.start];
    if (entry.slot >= LIMIT || !entry.generation) return INVALID_BACKGROUND_QUEUE~;
    BackgroundJob* job = session.engine.jobs[entry.slot];
    if (!job || job.session != session || job.generation != entry.generation || !job.queued || job.claimed || job.running || job.done) return INVALID_BACKGROUND_QUEUE~;
    ready.entries[ready.start] = {}; ready.start = (ready.start + 1) % LIMIT; ready.count--;
    job.claimed = true; return job;
}
fn void? enqueue_dedicated(BackgroundJob* job) @private
{
    DedicatedState* session = job.session;
    if (!session || session.engine != job.engine) return STALE_DEDICATED~;
    if (session.stopping || session.joined) return DEDICATED_CLOSED~;
    BackgroundLane* ready = &session.ready;
    if (ready.start >= LIMIT || ready.count > LIMIT) return INVALID_BACKGROUND_QUEUE~;
    if (ready.count == LIMIT) return CAPACITY~;
    ready.entries[(ready.start + ready.count) % LIMIT] = {job.slot, job.generation};
    ready.count++; job.queued = true; session.changed.signal()!!;
}
fn int dedicated_main(void* value) @private
{
    allocators::auto_create_temp = true;
    defer allocators::destroy_temp_allocators();
    DedicatedState* session = value; BackgroundEngine* engine = session.engine;
    engine.mx.lock()!!; session.worker = platform::thread_id(); engine.mx.unlock();
    defer dispose_session_local(session);
    fault error;
    if (catch err = initialize_session_local(session)) error = err;
    engine.mx.lock()!!; session.init_error = error; session.init_complete = true; session.changed.broadcast()!!; engine.mx.unlock();
    if (error) return 0;
    while (true)
    {
        engine.mx.lock()!!;
        while (!session.ready.count && !session.stopping) session.changed.wait(&engine.mx)!!;
        if (!session.ready.count && session.stopping) { engine.mx.unlock(); return 0; }
        BackgroundJob* job = claim_dedicated(session)!!;
        engine.mx.unlock(); background_worker(job);
    }
}
fn Dedicated? open_dedicated_with(App* app, SessionSetup setup) @private
{
    validate_app(app)!;
    if (app.global_mutating) return GLOBAL_BUSY~;
    BackgroundEngine* engine = background_engine(app)!;
    engine.mx.lock()!!; defer engine.mx.unlock();
    if (engine.stopping) return BACKGROUND_STOPPING~;
    uint slot = DEDICATED_LIMIT; uint lease_index = LIMIT; bool exhausted = false;
    foreach (i, session : engine.sessions)
    {
        if (session) continue;
        if (engine.session_generations[i] == ulong::max) { exhausted = true; continue; }
        slot = (uint)i; break;
    }
    if (slot == DEDICATED_LIMIT) return exhausted ? GENERATION_EXHAUSTED~ : CAPACITY~;
    exhausted = false;
    foreach (i, lease : engine.dedicated_leases)
    {
        if (lease.active) continue;
        if (lease.generation == ulong::max) { exhausted = true; continue; }
        lease_index = (uint)i; break;
    }
    if (lease_index == LIMIT) return exhausted ? GENERATION_EXHAUSTED~ : CAPACITY~;
    DedicatedState* session = mem::new(DedicatedState); defer catch mem::free(session);
    session.changed.init()!; defer catch session.changed.destroy()!!;
    session.engine = engine; session.slot = slot; session.generation = engine.session_generations[slot] + 1; session.owners = 1; session.setup = setup;
    session.native_thread.create(&dedicated_main, session)!;
    // The initializer can expose a scoped token even if it later fails. Reserve
    // its identity once the native thread starts, so a retry cannot reuse it.
    engine.session_generations[slot] = session.generation;
    defer catch
    {
        session.stopping = true; session.changed.broadcast()!!;
        engine.mx.unlock(); (void)session.native_thread.join()!!; engine.mx.lock()!!;
    }
    if (setup.initialize)
    {
        while (!session.init_complete) session.changed.wait(&engine.mx)!;
        if (session.init_error) return session.init_error~;
    }
    engine.sessions[slot] = session;
    DedicatedLease* lease = &engine.dedicated_leases[lease_index]; lease.generation++; lease.slot = slot; lease.active = true;
    engine.live_dedicated_leases++;
    return {app, app.identity, engine.identity, lease.generation, lease_index + 1};
}
fn Dedicated? open_dedicated(App* app) => open_dedicated_with(app, {});
fn Dedicated? Dedicated.clone(self)
{
    DedicatedState* session = dedicated_slot(self)!;
    if (self.app.global_mutating) return GLOBAL_BUSY~;
    BackgroundEngine* engine = self.app.background;
    foreach (i, &lease : engine.dedicated_leases)
    {
        if (lease.active || lease.generation == ulong::max) continue;
        lease.generation++; lease.slot = session.slot; lease.active = true; session.owners++; engine.live_dedicated_leases++;
        return {self.app, self.app_identity, self.engine_identity, lease.generation, (uint)i + 1};
    }
    return CAPACITY~;
}
fn Dedicated Dedicated.take(&self) { Dedicated result = *self; *self = {}; return result; }
fn DedicatedStatus? Dedicated.status(self)
{
    DedicatedState* session = dedicated_slot(self)!;
    session.engine.mx.lock()!!; defer session.engine.mx.unlock();
    DedicatedPhase phase = session.joined ? DedicatedPhase.CLOSED : session.stopping ? DedicatedPhase.STOPPING :
        session.worker ? DedicatedPhase.RUNNING : DedicatedPhase.STARTING;
    return {phase, session.worker, session.owners, session.jobs};
}
fn void stop_dedicated(DedicatedState* session) @private
{
    if (session.joined || session.closing) return;
    BackgroundEngine* engine = session.engine; App* app = engine.app;
    session.closing = true;
    engine.mx.lock()!!; session.stopping = true;
    Waker[LIMIT] targets; uint count = 0;
    foreach (job : engine.jobs)
    {
        if (!job || job.session != session) continue;
        job.cancelled = true; background_timer_clear(job);
        if (!job.running && !job.queued) job.done = true;
        if (job.receiver) targets[count++] = job.target;
    }
    session.changed.broadcast()!!; engine.mx.unlock();
    foreach (target : targets[:count]) { if (try slot = waker_slot(target)) cancel_task(app, target.slot - 1); }
    (void)session.native_thread.join()!!;
    engine.mx.lock()!!; session.joined = true; engine.mx.unlock();
    collect_background(engine);
    session.closing = false;
}
fn void? Dedicated.cancel(self)
{
    DedicatedState* session = dedicated_slot(self)!;
    if (self.app.global_mutating) return GLOBAL_BUSY~;
    stop_dedicated(session); reclaim_dedicated(session);
}
fn void? Dedicated.release(&self)
{
    if (!self.app) return;
    DedicatedState* session = dedicated_slot(*self)!; BackgroundEngine* engine = self.app.background;
    engine.dedicated_leases[self.lease - 1].active = false; engine.live_dedicated_leases--; session.owners--; *self = {};
    if (!session.owners) stop_dedicated(session);
    reclaim_dedicated(session);
}
