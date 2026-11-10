// Original background timer scheduling; selected upstream behavior: port-map.md.
module gpui;
import std::thread, std::time::clock;
struct BackgroundSleepStatus { bool waiting; ulong deadline; }
fn ulong background_clock() @private => (ulong)clock::now() / 1_000_000;
fn ulong? background_time(BackgroundEngine* engine) @private
{
    if (!engine.timer_clock) return INVALID_TIMER_CLOCK~;
    ulong now = engine.timer_clock();
    if (engine.timer_clock_started && now < engine.timer_last) return INVALID_TIMER_CLOCK~;
    return now;
}
fn void background_timer_clear(BackgroundJob* job) @private
{
    if (!job.timer_waiting) return;
    job.timer_waiting = false; job.engine.timer_changed.signal()!!;
}
fn void background_timer_fail(BackgroundJob* job, fault error) @private
{
    background_timer_clear(job);
    if (job.running || job.queued) { job.timer_error = error; return; }
    job.error = error; job.done = true; job.engine.signal.set()!!;
}
fn void fail_background_timers(BackgroundEngine* engine, fault error) @private
{
    engine.timer_fault = error;
    foreach (job : engine.jobs)
    {
        if (job && job.timer_waiting && !job.done && !job.cancelled) background_timer_fail(job, error);
    }
}
fn void? promote_background_timers(BackgroundEngine* engine) @private
{
    // Caller holds engine.mx. Read one clock snapshot for the entire due batch.
    ulong now = background_time(engine)!;
    engine.timer_last = now; engine.timer_clock_started = true;
    while (true)
    {
        BackgroundJob* first = null;
        foreach (job : engine.jobs)
        {
            if (!job || !job.timer_waiting || job.done || job.cancelled || job.timer_deadline > now) continue;
            if (!first || job.timer_deadline < first.timer_deadline ||
                (job.timer_deadline == first.timer_deadline && job.timer_order < first.timer_order)) first = job;
        }
        if (!first) return;
        first.timer_waiting = false;
        if (first.queued) continue;
        if (first.running) { first.wake_requested = true; continue; }
        if (catch err = engine.pool.try_add_task(&background_worker, first)) { background_timer_fail(first, err); }
        else { first.queued = true; }
    }
}
fn int background_timer_main(void* value) @private
{
    BackgroundEngine* engine = value;
    engine.mx.lock()!!; defer engine.mx.unlock();
    while (!engine.stopping && !engine.timer_fault)
    {
        if (catch err = promote_background_timers(engine)) { fail_background_timers(engine, err); return 0; }
        bool waiting = false; ulong nearest = ulong::max;
        foreach (job : engine.jobs)
        {
            if (job && job.timer_waiting && !job.done && !job.cancelled)
            {
                waiting = true; if (job.timer_deadline < nearest) nearest = job.timer_deadline;
            }
        }
        if (!waiting)
        {
            if (catch err = engine.timer_changed.wait(&engine.mx)) { fail_background_timers(engine, err); return 0; }
            continue;
        }
        ulong now;
        if (try observed = background_time(engine)) { now = observed; }
        else { fail_background_timers(engine, INVALID_TIMER_CLOCK); return 0; }
        engine.timer_last = now; engine.timer_clock_started = true;
        if (nearest <= now) continue;
        ulong remaining = min(nearest - now, (ulong)uint::max - 1);
        if (catch err = engine.timer_changed.wait_timeout(&engine.mx, remaining))
        {
            if (err != thread::WAIT_TIMEOUT) { fail_background_timers(engine, err); return 0; }
        }
    }
    return 0;
}
fn void? background_sleep(BackgroundJob* job, ulong value, bool relative) @private
{
    if (job.input_busy) return BORROW_CONFLICT~;
    if (!job.poll) return INVALID_POLL~;
    BackgroundEngine* engine = job.engine;
    engine.mx.lock()!!; defer engine.mx.unlock();
    if (engine.stopping || job.cancelled) return TASK_CANCELLED~;
    if (engine.timer_fault) return engine.timer_fault~;
    ulong now = background_time(engine)!;
    if (relative && value > ulong::max - now) return TIMER_OVERFLOW~;
    if (engine.timer_order == ulong::max) return GENERATION_EXHAUSTED~;
    if (!engine.timer_started)
    {
        engine.timer_thread.create(&background_timer_main, engine)!;
        engine.timer_started = true;
    }
    job.timer_deadline = relative ? now + value : value;
    job.timer_order = ++engine.timer_order; job.timer_waiting = true;
    engine.timer_last = now; engine.timer_clock_started = true;
    engine.timer_changed.signal()!!;
}
