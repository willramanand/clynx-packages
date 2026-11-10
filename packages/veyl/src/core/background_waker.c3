// Checked weak wake directory. No per-waker allocation, ownership or implicit
// retain. Process-lifetime synchronized storage outlives freed engines/apps.
module gpui;
import std::thread;
struct BackgroundWaker { ulong engine, job; uint directory, slot; }
struct BackgroundEntry @private { BackgroundEngine* engine; ulong generation; }
struct BackgroundDirectory @private
{
    thread::Mutex mx;
    BackgroundEntry[LIMIT] entries;
    fault error;
}
BackgroundDirectory background_directory @private;
thread::OnceFlag background_directory_once @private;
fn void init_background_directory() @private
{
    if (catch err = background_directory.mx.init()) background_directory.error = err;
}
fn void? register_background_engine(BackgroundEngine* engine) @private
{
    background_directory_once.call(&init_background_directory);
    if (background_directory.error) return background_directory.error~;
    background_directory.mx.lock()!!; defer background_directory.mx.unlock();
    bool exhausted = false;
    foreach (i, &entry : background_directory.entries)
    {
        if (entry.engine) continue;
        if (entry.generation == ulong::max) { exhausted = true; continue; }
        entry.generation++; entry.engine = engine;
        engine.directory = (uint)i + 1; engine.directory_generation = entry.generation; return;
    }
    return exhausted ? GENERATION_EXHAUSTED~ : CAPACITY~;
}
fn bool BackgroundWaker.equals(self, BackgroundWaker other) =>
    self.directory == other.directory && self.engine == other.engine && self.slot == other.slot && self.job == other.job;
fn BackgroundWaker background_waker(BackgroundJob* job) @private =>
    {job.engine.directory_generation, job.generation, job.engine.directory, job.slot + 1};
fn bool? BackgroundWaker.wake(self)
{
    // Validate indices before touching any process or app state. The directory
    // lock pins an engine until the nested engine lock and enqueue finish.
    if (!self.directory || self.directory > LIMIT || !self.engine || !self.slot || self.slot > LIMIT || !self.job) return false;
    background_directory_once.call(&init_background_directory);
    if (background_directory.error) return background_directory.error~;
    background_directory.mx.lock()!!; defer background_directory.mx.unlock();
    BackgroundEntry* entry = &background_directory.entries[self.directory - 1];
    if (!entry.engine || entry.generation != self.engine) return false;
    BackgroundEngine* engine = entry.engine;
    engine.mx.lock()!!; defer engine.mx.unlock();
    if (engine.stopping) return false;
    BackgroundJob* job = engine.jobs[self.slot - 1];
    if (!job || job.generation != self.job || !job.poll || job.done || job.cancelled) return false;
    if (job.queued) return true;
    if (job.running) { job.wake_requested = true; return true; }
    engine.pool.try_add_task(&background_worker, job)!;
    job.queued = true; return true;
}
fn void stop_background_engine(BackgroundEngine* engine) @private
{
    // All paths needing both locks use directory -> engine order. Remove weak
    // authority before shutdown can join/free anything a waker might inspect.
    background_directory.mx.lock()!!;
    engine.mx.lock()!!;
    engine.stopping = true;
    BackgroundEntry* entry = &background_directory.entries[engine.directory - 1];
    entry.engine = null;
    background_directory.mx.unlock();
    // Caller receives engine.mx locked to mark every job cancelled atomically.
}
