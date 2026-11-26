// Original deterministic weighted adaptation of pinned GPUI scheduler priorities.
// Same 60:30:10 relative weights; exact upstream probability policy not claimed.
module gpui;
import std::thread;
excuse { INVALID_BACKGROUND_PRIORITY, INVALID_BACKGROUND_QUEUE }
// REALTIME_AUDIO never enters a lane: it runs only through gpui::spawn_realtime
// (pinned executor.rs:140, dispatcher.rs:108-110); queued spawns reject it.
enum BackgroundPriority : uint { HIGH, MEDIUM, LOW, REALTIME_AUDIO }
struct BackgroundReady @private { uint slot; ulong generation; }
struct BackgroundLane @private { BackgroundReady[LIMIT] entries; uint start, count; }
struct BackgroundReadyState @private { BackgroundLane[3] lanes; uint count, cursor; }
struct BackgroundChoice @private { BackgroundReady entry; uint lane, cursor; }
const BackgroundPriority[10] BACKGROUND_TURNS = {
    BackgroundPriority.HIGH, BackgroundPriority.MEDIUM, BackgroundPriority.HIGH, BackgroundPriority.LOW,
    BackgroundPriority.HIGH, BackgroundPriority.MEDIUM, BackgroundPriority.HIGH, BackgroundPriority.HIGH,
    BackgroundPriority.MEDIUM, BackgroundPriority.HIGH
};
fn void? validate_background_priority(BackgroundPriority priority) @private
{
    if (priority != BackgroundPriority.HIGH && priority != BackgroundPriority.MEDIUM && priority != BackgroundPriority.LOW) return INVALID_BACKGROUND_PRIORITY~;
}
fn void? validate_background_ready(BackgroundReadyState* ready) @private
{
    if (!ready || ready.count > LIMIT || ready.cursor >= 10) return INVALID_BACKGROUND_QUEUE~;
    uint total = 0;
    foreach (lane : ready.lanes)
    {
        if (lane.start >= LIMIT || lane.count > LIMIT) return INVALID_BACKGROUND_QUEUE~;
        total += lane.count;
    }
    if (total != ready.count) return INVALID_BACKGROUND_QUEUE~;
}
fn BackgroundChoice? choose_background_ready(BackgroundReadyState* ready) @private
{
    validate_background_ready(ready)!;
    if (!ready.count) return CAPACITY~;
    for (uint i = 0; i < 10; i++)
    {
        uint turn = (ready.cursor + i) % 10; uint lane = (uint)BACKGROUND_TURNS[turn];
        if (ready.lanes[lane].count) return {ready.lanes[lane].entries[ready.lanes[lane].start], lane, (turn + 1) % 10};
    }
    return INVALID_BACKGROUND_QUEUE~;
}
fn BackgroundJob*? claim_background_ready(BackgroundEngine* engine) @private
{
    BackgroundChoice choice = choose_background_ready(&engine.ready)!;
    if (choice.entry.slot >= LIMIT || !choice.entry.generation) return INVALID_BACKGROUND_QUEUE~;
    BackgroundJob* job = engine.jobs[choice.entry.slot];
    if (!job || job.session || job.generation != choice.entry.generation || !job.queued || job.claimed || job.running || job.done ||
        (uint)job.priority != choice.lane) return INVALID_BACKGROUND_QUEUE~;
    BackgroundLane* lane = &engine.ready.lanes[choice.lane];
    lane.entries[lane.start] = {}; lane.start = (lane.start + 1) % LIMIT; lane.count--;
    engine.ready.count--; engine.ready.cursor = choice.cursor; job.claimed = true; return job;
}
fn void? enqueue_background(BackgroundJob* job) @private
{
    BackgroundEngine* engine = job.engine;
    validate_background_priority(job.priority)!;
    if (engine.stopping) return BACKGROUND_STOPPING~;
    if (job.queued || job.claimed || job.running || job.done || job.cancelled) return INVALID_BACKGROUND_QUEUE~;
    if (job.session) return enqueue_dedicated(job);
    validate_background_ready(&engine.ready)!;
    engine.pool.mx.lock()!!; bool stopped = engine.pool.state != thread::ThreadPoolState.RUNNING; engine.pool.mx.unlock();
    if (stopped) return thread::POOL_SHUTDOWN~;
    if (engine.ready.count == LIMIT) return CAPACITY~;
    BackgroundLane* lane = &engine.ready.lanes[(uint)job.priority];
    lane.entries[(lane.start + lane.count) % LIMIT] = {job.slot, job.generation};
    lane.count++; engine.ready.count++; job.queued = true;
    engine.ready_changed.signal()!!;
}
fn void drain_background(void* value) @private
{
    BackgroundEngine* engine = value;
    while (true)
    {
        engine.mx.lock()!!;
        while (!engine.ready.count && !engine.stopping) engine.ready_changed.wait(&engine.mx)!!;
        if (!engine.ready.count && engine.stopping) { engine.mx.unlock(); return; }
        // Cancellation keeps a queued marker alive until this checked claim.
        // The entry still runs its cancellation path before payload collection.
        BackgroundJob* job = claim_background_ready(engine)!!;
        engine.mx.unlock(); background_worker(job);
    }
}
