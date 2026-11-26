// Image cache loader (W3B step 3): one gpui::Dedicated decode thread per App
// (design D3), job = bounded read (PATH only) -> image::decode_pixels -> done.
// Completion is collected on the main thread by a foreground collector task
// woken by each job task; it publishes, updates entries and calls
// App.invalidate (design D4). Adapts pinned GPUI f0d896f2
// crates/gpui/src/asset_cache.rs CachedLoad (background load, notify on
// completion) and crates/gpui/src/elements/image_cache.rs ImageCacheItem,
// Copyright Zed Industries, Apache-2.0; see third_party/gpui/LICENSE-APACHE.txt.
// C3 has no Arc/Send: the job and the cache share one JobShared through an
// explicit atomic reference count; nothing else crosses threads.
module image_cache;
import gpui, gpui::background, gpui::tasks, gpui::future, image, platform::files, std::atomic, std::core::mem;

// Shared between the cache (main thread) and one decode job. refs counts the
// cache's job slot and the job input; the last release frees it. Only the
// cancel token is touched by both sides while both hold references.
struct JobShared @private
{
    Atomic{uint} refs;
    image::Cancel cancel;
    SourceKind kind;
    char[] bytes;        // encoded input (EMBEDDED, BYTES); the worker takes it
    char[] path, root;   // PATH only; owned copies
    files::Reader reader;
    image::Limits limits;
    Atomic{uint}* app_jobs;  // the App's decoder job count; dropped on free
}
fn void release_shared(JobShared* shared) @private
{
    if (!shared || shared.refs.sub(1) != 1) return;
    if (shared.app_jobs) shared.app_jobs.sub(1);
    if (shared.bytes.len) mem::free(shared.bytes);
    if (shared.path.len) mem::free(shared.path);
    if (shared.root.len) mem::free(shared.root);
    mem::free(shared);
}
// Job input owns one JobShared reference. Disposed on the app thread when the
// executor drops a job that never ran; a running job takes it first.
struct JobInput { JobShared* shared; }
fn void JobInput.dispose(&self) { release_shared(self.shared); *self = {}; }
// Decoded frames or the fault that ended the job. Disposing frees pixels on
// whichever thread holds the result (late results die on the worker).
struct JobResult { image::Decoded decoded; fault error; }
fn void JobResult.dispose(&self) { self.decoded.dispose(); *self = {}; }

alias JobTask = tasks::Task{JobResult};
alias JobContext = background::Context{JobInput, JobResult};

// Runs on the decode thread. Touches only its JobShared and its own buffers.
fn void? run_job(JobContext context) @private
{
    JobInput input = context.take_input()!;
    JobShared* shared = input.shared;
    JobResult result;
    char[] encoded = shared.bytes;
    shared.bytes = {};
    if (shared.kind == SourceKind.PATH)
    {
        char[]? read = shared.reader.read((String)shared.path, (String)shared.root, shared.limits, &shared.cancel);
        if (catch error = read) { result.error = error; }
        else { encoded = read; }
    }
    if (!result.error)
    {
        image::Decoded? decoded = image::decode_pixels(encoded, shared.limits, &shared.cancel);
        if (catch error = decoded) { result.error = error; }
        else { result.decoded = decoded; }
    }
    if (encoded.len) mem::free(encoded);
    // Late result (deadline, remove, close): drop pixels here, off the main
    // thread, and never hand them back for publish.
    if (!result.error && shared.cancel.requested()) { result.decoded.dispose(); result.error = image::CANCELLED; }
    // Drop the job's reference before completing: once the task reads
    // finished, the cache's release is the last one, so the App job count
    // drops on the main thread where waiting caches can be started.
    input.dispose();
    if (catch error = context.complete_adopt(&result)) { result.dispose(); return error~; }
}

// One decode thread per App, shared by every cache on that App's thread.
// The table holds the only lease; the last cache to close releases it.
// jobs counts the App's live decode jobs across all its caches: App task
// slots are per App, so the per-cache in_flight cap alone does not bound
// them. Loads past APP_IN_FLIGHT stay queued until an App job ends.
struct Decoder @private { gpui::App* app; ulong app_identity; gpui::Dedicated lease; uint users; Atomic{uint}* jobs; }
const uint DECODER_LIMIT @private = 8;
const uint APP_IN_FLIGHT = MAX_IN_FLIGHT;
tlocal Decoder[DECODER_LIMIT] decoders @private;

fn void? acquire_decoder(Cache* cache) @private
{
    gpui::App* app = cache.app;
    foreach (&decoder : decoders)
    {
        if (decoder.users && decoder.app == app && decoder.app_identity == app.identity)
        {
            decoder.users++;
            cache.decoder = decoder.lease;
            cache.app_jobs = decoder.jobs;
            cache.decoder_held = true;
            return;
        }
    }
    foreach (&decoder : decoders)
    {
        if (decoder.users) continue;
        gpui::Dedicated lease = gpui::open_dedicated(app)!;
        *decoder = { app, app.identity, lease, 1, mem::new(Atomic{uint}) };
        cache.decoder = lease;
        cache.app_jobs = decoder.jobs;
        cache.decoder_held = true;
        return;
    }
    return image::CAPACITY~;
}
fn void release_decoder(gpui::App* app, ulong app_identity) @private
{
    foreach (&decoder : decoders)
    {
        if (!decoder.users || decoder.app != app || decoder.app_identity != app_identity) continue;
        if (--decoder.users) return;
        // Joins the decode thread: a decoder stuck inside a native call
        // blocks here (it cannot be killed; see design Format bump, security).
        (void)decoder.lease.release();
        // Joined: every job input is gone. A non-zero count would mean a
        // job still references the counter, so it leaks instead.
        if (!decoder.jobs.load()) mem::free(decoder.jobs);
        *decoder = {};
        return;
    }
}

// Foreground collector: polled on the main thread whenever a job task ends.
struct CollectorState @private { Handle handle; }
alias Collector = tasks::Task{uint};
alias CollectorContext = future::Context{CollectorState, uint};

fn gpui::TaskPoll? collect(CollectorContext context) @private
{
    CollectorState state = context.read()!;
    Cache* cache = state.handle.get() ?? null;
    if (!cache) { context.complete(0)!; return gpui::TaskPoll.READY; }
    // Re-entered from inside a cache operation: that operation pumps when
    // it ends (end_busy), so this poll is not lost.
    if (cache.busy) { cache.collect_pending = true; return gpui::TaskPoll.PENDING; }
    cache.busy = true;
    pump_locked(cache);
    cache.busy = false;
    if (!cache.active_jobs && !queued_count(cache)) { context.complete(0)!; return gpui::TaskPoll.READY; }
    return gpui::TaskPoll.PENDING;
}

fn gpui::Waker? ensure_collector(Cache* cache) @private
{
    if (cache.collector.token.app)
    {
        bool? finished = cache.collector.is_finished();
        if (try finished) { if (!finished) return cache.collector.waker(); }
        (void)cache.collector.release();
        cache.collector = {};
    }
    CollectorState state = { cache.handle() };
    cache.collector = future::adopt{CollectorState, uint}(cache.app, &state, &collect)!;
    return cache.collector.waker();
}

// Starts queued loads, oldest first, while this cache's and the App's job
// slots are free. A load that cannot start fails its entry. Loads held only
// by the App cap stay queued; kick_waiting starts them when an App job ends.
fn void dispatch(Cache* cache) @private
{
    while (cache.active_jobs < cache.limits.in_flight)
    {
        int index = oldest_queued(cache);
        if (index < 0) return;
        Entry* entry = &cache.entries[index];
        if (!cache.decoder_held)
        {
            if (catch error = acquire_decoder(cache)) { entry.queued = false; fail_entry(cache, entry, error); continue; }
        }
        if (cache.app_jobs.load() >= APP_IN_FLIGHT) return;
        entry.queued = false;
        if (catch error = start_job(cache, index)) fail_entry(cache, entry, error);
    }
}

fn void? start_job(Cache* cache, int index) @private
{
    Entry* entry = &cache.entries[index];
    uint slot = MAX_IN_FLIGHT;
    foreach (i, job : cache.jobs) { if (!job.active) { slot = (uint)i; break; } }
    if (slot == MAX_IN_FLIGHT) return image::CAPACITY~;
    gpui::Waker collector = ensure_collector(cache)!;
    JobShared* shared = mem::new(JobShared);
    shared.refs.store(2);
    shared.app_jobs = cache.app_jobs;
    shared.app_jobs.add(1);
    shared.kind = entry.key.kind;
    shared.reader = cache.reader;
    shared.limits = { .max_encoded = cache.limits.encoded };
    // Encoded bytes move into the job; the key keeps its own copy.
    switch (entry.key.kind)
    {
        case PATH:
            shared.path = copy_bytes(entry.key.data);
            shared.root = copy_bytes(cache.root);
        case BYTES:
            shared.bytes = copy_bytes(entry.key.data);
        default:
            shared.bytes = entry.pending;
            entry.pending = {};
    }
    JobInput input = { shared };
    JobTask? task = background::adopt_on{JobInput, JobResult}(cache.decoder, &input, &run_job);
    if (catch error = task)
    {
        input.dispose();
        release_shared(shared);
        return error~;
    }
    Job* job = &cache.jobs[slot];
    *job = { .task = task, .shared = shared, .entry = (uint)index + 1, .active = true };
    entry.job = slot + 1;
    cache.active_jobs++;
    bump(&cache.statistics.loads);
    bool? registered = job.task.register_waker(collector);
    if (catch error = registered) { orphan_job(cache, entry); return error~; }
    if (!registered) { orphan_job(cache, entry); return gpui::STALE_TASK~; }
}

fn char[] copy_bytes(char[] data) @private
{
    if (!data.len) return {};
    char[] copy = mem::new_array(char, data.len);
    foreach (i, byte : data) copy[i] = byte;
    return copy;
}

// Detaches a running job from its entry and asks it to stop. The job keeps
// its slot (and counts in flight) until it really ends: a hung decoder cannot
// be killed, and the slot cap stops new jobs piling up behind it.
fn void orphan_job(Cache* cache, Entry* entry) @private
{
    if (!entry.job) return;
    Job* job = &cache.jobs[entry.job - 1];
    job.shared.cancel.request();
    job.entry = 0;
    entry.job = 0;
}

// Collects finished jobs: publish on the main thread or fail the entry.
// Results of orphaned jobs are disposed and counted, never published.
fn void harvest(Cache* cache) @private
{
    foreach (&job : cache.jobs)
    {
        if (!job.active) continue;
        bool? finished = job.task.is_finished();
        if (try finished) { if (!finished) continue; }
        JobResult result;
        fault error;
        gpui::TaskStatus? status = job.task.status();
        if (catch failure = status) { error = failure; }
        else if (status.phase == gpui::TaskPhase.READY)
        {
            JobResult? taken = job.task.take_result();
            if (catch take_error = taken) { error = take_error; }
            else { result = taken; }
        }
        else { error = status.error ? status.error : image::CANCELLED; }
        (void)job.task.release();
        release_shared(job.shared);
        uint owner = job.entry;
        *job = {};
        cache.active_jobs--;
        if (!owner)
        {
            bump(&cache.statistics.late_dropped);
            result.dispose();
            continue;
        }
        Entry* entry = &cache.entries[owner - 1];
        entry.job = 0;
        complete_entry(cache, entry, &result, error ? error : result.error);
        result.dispose();
    }
}
