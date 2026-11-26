// Keyed image cache with LRU or retain-all policy (W3B step 3, CPU only).
// Adapts pinned GPUI f0d896f2 crates/gpui/src/elements/image_cache.rs
// (ImageCache trait load -> None while loading, RetainAllImageCache
// load/clear/remove/len/is_empty, AnyImageCache handle) and
// crates/gpui/src/asset_cache.rs CachedLoad, Copyright Zed Industries,
// Apache-2.0; see third_party/gpui/LICENSE-APACHE.txt.
// Deviations (design D1-D4): LRU is the default policy with entry, byte,
// in-flight, encoded-size and deadline caps; RETAIN_ALL keeps pinned
// never-evict semantics but fails new loads at its caps; keys compare exact
// bytes; completion invalidates the whole App.
// Main-thread ownership: every method checks the creating thread. Handles are
// checked weak references through a per-thread table (slot + generation).
// A Cache must be closed before its memory is freed or reused; Handle.get
// cannot detect a cache freed without close. Deadlines run from admission
// (queue wait included). These are runtime checks, not a memory-safety
// guarantee.
module image_cache;
import gpui, gpui::tasks, image, assets, platform, platform::files, std::atomic, std::time::clock, std::core::mem;

excuse { CACHE_CLOSED, CACHE_MOVED, CACHE_BUSY, INVALID_CACHE, STALE_CACHE, NOT_CACHED, TIMED_OUT }

enum Policy : uint { LRU, RETAIN_ALL }
enum Phase : uint { LOADING, READY, FAILED }

const uint DEFAULT_ENTRIES = 256;
const uint MAX_ENTRIES = 4096;
const usz DEFAULT_BYTES = 256 * 1024 * 1024;
const usz MAX_BYTES = (usz)2048 * 1024 * 1024;
const uint DEFAULT_IN_FLIGHT = 4;
const uint MAX_IN_FLIGHT = 8;
const ulong DEFAULT_DEADLINE_MS = 10_000;
const ulong MAX_DEADLINE_MS = 600_000;
// LRU may admit past its entry cap while every entry was used this frame
// (counted as an overrun, trimmed at end_frame); twice the cap is the hard
// ceiling, past it loads fail CAPACITY uncached.
const uint OVERRUN_FACTOR = 2;

// Zero fields take the defaults; non-zero fields must not exceed the maxima.
// encoded caps one item's encoded bytes (files::encoded_cap rules).
struct CacheLimits { uint entries; usz bytes; uint in_flight; usz encoded; ulong deadline_ms; }
// image is a clone when phase == READY; the caller releases it.
struct LoadState { Phase phase; image::Owner image; fault error; }
// Every cap breach is visible: overruns counts admissions past a cap,
// rejected counts loads refused at the hard ceiling or RETAIN_ALL caps.
struct CacheStats
{
    ulong hits, misses, loads, completed, failed, timed_out, cancelled, late_dropped, evictions, overruns, rejected;
    uint entries, in_flight, queued;
    usz bytes, peak_bytes;
}
alias ClockFn = fn ulong();

struct Entry @private
{
    Key key;
    Phase phase;
    image::Owner image;
    fault error;
    ulong stamp, frame, started, queued_seq;
    usz cost, encoded;
    char[] pending;
    uint job;
    bool used, queued;
}
struct Job @private { JobTask task; JobShared* shared; uint entry; bool active; }

struct Cache
{
    Cache* anchor;
    uint thread, slot;
    ulong generation;
    bool closed, busy, changed, decoder_held, collect_pending;
    gpui::App* app;
    ulong app_identity;
    image::Registry* images;
    assets::Source source;
    assets::Registry blobs;
    files::Reader reader;
    char[] root;
    CacheLimits limits;
    Policy policy;
    ClockFn clock;
    Entry[] entries;
    uint count;
    Job[MAX_IN_FLIGHT] jobs;
    uint active_jobs;
    gpui::Dedicated decoder;
    Atomic{uint}* app_jobs;  // shared by the App's caches while decoder_held
    Collector collector;
    ulong tick, epoch, seq;
    CacheStats statistics;
}

// Checked weak reference (pinned AnyImageCache): slot + generation in a
// per-thread table; a closed or moved cache fails STALE_CACHE.
struct Handle { uint slot; ulong generation; }
struct Registered @private { Cache* cache; ulong generation; }
const uint HANDLE_LIMIT = 256;
tlocal Registered[HANDLE_LIMIT] registered @private;
tlocal ulong next_generation @private = 1;

fn Cache*? Handle.get(self)
{
    if (!self.slot || self.slot > HANDLE_LIMIT) return STALE_CACHE~;
    Registered entry = registered[self.slot - 1];
    if (!entry.cache || entry.generation != self.generation) return STALE_CACHE~;
    if (entry.cache.anchor != entry.cache || entry.cache.closed) return STALE_CACHE~;
    return entry.cache;
}
fn Handle Cache.handle(&self) => { self.slot, self.generation };

fn ulong monotonic_ms() @private => (ulong)clock::now() / 1_000_000;
fn void bump(ulong* counter) @private { if (*counter < ulong::max) *counter = *counter + 1; }

fn void? cache_ok(Cache* cache) @private
{
    if (!cache || !cache.anchor || cache.closed) return CACHE_CLOSED~;
    if (cache.anchor != cache) return CACHE_MOVED~;
    if (cache.thread != platform::thread_id()) return image::WRONG_THREAD~;
    if (cache.busy) return CACHE_BUSY~;
}

fn CacheLimits? effective(CacheLimits limits) @private
{
    CacheLimits value = limits;
    if (!value.entries) value.entries = DEFAULT_ENTRIES;
    if (!value.bytes) value.bytes = DEFAULT_BYTES;
    if (!value.in_flight) value.in_flight = DEFAULT_IN_FLIGHT;
    if (!value.deadline_ms) value.deadline_ms = DEFAULT_DEADLINE_MS;
    value.encoded = files::encoded_cap({ .max_encoded = value.encoded });
    if (value.entries > MAX_ENTRIES || value.bytes > MAX_BYTES || value.in_flight > MAX_IN_FLIGHT ||
        value.deadline_ms > MAX_DEADLINE_MS || (limits.encoded && limits.encoded > (usz)image::MAX_ENCODED)) return INVALID_CACHE~;
    return value;
}

// source may be {} (EMBEDDED loads then fail MISSING). reader {} fails PATH
// loads UNSUPPORTED; the Windows app passes files::system(). root, when set,
// is the directory every PATH load must resolve under (design D9).
fn void? Cache.init(&self, gpui::App* app, image::Registry* images, assets::Source source = {}, CacheLimits limits = {},
    Policy policy = Policy.LRU, files::Reader reader = {}, String root = "")
{
    if (self.anchor) return image::ALREADY_INITIALIZED~;
    if (!app || !images) return INVALID_CACHE~;
    if (root.len) files::check_root(root)!;
    CacheLimits bound = effective(limits)!;
    uint slot = HANDLE_LIMIT;
    foreach (i, entry : registered) { if (!entry.cache) { slot = (uint)i; break; } }
    if (slot == HANDLE_LIMIT) return image::CAPACITY~;
    assets::Source pin;
    if (source.registry) pin = source.clone()!;
    defer catch { if (pin.registry) (void)pin.release(); }
    self.blobs.init()!;
    self.anchor = self; self.thread = platform::thread_id(); self.slot = slot + 1; self.generation = next_generation++;
    self.app = app; self.app_identity = app.identity; self.images = images; self.source = pin.take();
    self.reader = reader; self.root = copy_bytes(root); self.limits = bound; self.policy = policy;
    self.clock = &monotonic_ms;
    self.entries = mem::new_array(Entry, (sz)bound.entries * OVERRUN_FACTOR);
    registered[slot] = { self, self.generation };
}

// Test hook: replaces the deadline clock (milliseconds, monotonic).
fn void? Cache.set_clock(&self, ClockFn value)
{
    cache_ok(self)!;
    if (!value) return INVALID_CACHE~;
    self.clock = value;
}

fn int find(Cache* cache, SourceKind kind, ulong hash, char[] data) @private
{
    foreach (i, &entry : cache.entries)
    {
        if (entry.used && entry.key.matches(kind, hash, data)) return (int)i;
    }
    return -1;
}

fn LoadState state_of(Entry* entry) @private
{
    LoadState state = { .phase = entry.phase, .error = entry.error };
    if (entry.phase == Phase.READY)
    {
        image::Owner? clone = entry.image.clone();
        if (catch error = clone) return { .phase = Phase.FAILED, .error = error };
        state.image = clone;
    }
    return state;
}

// Bounds checked before anything is copied or a key is built.
fn void? check_source(Cache* cache, ImageSource source) @private
{
    switch (source.kind)
    {
        case EMBEDDED:
            if (!source.text.len || source.text.len > assets::NAME_BYTES) return assets::INVALID_NAME~;
        case PATH:
            files::check_path(source.text)!;
        case BYTES:
            if (!source.bytes.len) return image::INVALID_IMAGE~;
            if (source.bytes.len > cache.limits.encoded) return image::CAPACITY~;
        case OWNER:
            return INVALID_CACHE~;
    }
}

fn void touch(Cache* cache, Entry* entry) @private
{
    entry.stamp = ++cache.tick;
    entry.frame = cache.epoch;
}

// Pinned ImageCache::load: READY with the image, LOADING while the job runs
// (pinned None), FAILED with the fault. OWNER sources pass through uncached.
// Invalid or over-cap sources return FAILED without caching anything.
fn LoadState? Cache.load(&self, ImageSource source)
{
    cache_ok(self)!;
    if (source.kind == SourceKind.OWNER) return { .phase = Phase.READY, .image = source.owner.clone()! };
    if (catch error = check_source(self, source))
    {
        bump(&self.statistics.rejected);
        return { .phase = Phase.FAILED, .error = error };
    }
    self.busy = true;
    defer end_busy(self);
    expire(self);
    // Free finished slots now, not only when the collector next runs.
    if (self.active_jobs >= self.limits.in_flight) harvest(self);
    char[] data = source_data(source);
    ulong hash = key_hash(source.kind, data);
    int found = find(self, source.kind, hash, data);
    if (found >= 0)
    {
        Entry* entry = &self.entries[found];
        bump(&self.statistics.hits);
        touch(self, entry);
        flush_changes(self);
        return state_of(entry);
    }
    bump(&self.statistics.misses);
    if (self.policy == Policy.RETAIN_ALL)
    {
        if (self.count >= self.limits.entries || self.statistics.bytes >= self.limits.bytes)
        {
            bump(&self.statistics.rejected);
            flush_changes(self);
            return { .phase = Phase.FAILED, .error = image::CAPACITY };
        }
    }
    bool overrun = self.policy == Policy.LRU && make_room(self, true, -1);
    int slot = -1;
    foreach (i, entry : self.entries) { if (!entry.used) { slot = (int)i; break; } }
    if (slot < 0)
    {
        bump(&self.statistics.rejected);
        flush_changes(self);
        return { .phase = Phase.FAILED, .error = image::CAPACITY };
    }
    // Counted only once the admission really takes a slot.
    if (overrun) bump(&self.statistics.overruns);
    Entry* entry = &self.entries[slot];
    *entry = { .key = make_key(source), .phase = Phase.LOADING, .used = true, .started = self.clock() };
    touch(self, entry);
    self.count++;
    if (source.kind == SourceKind.BYTES) entry.encoded = data.len;
    if (source.kind == SourceKind.EMBEDDED)
    {
        // Source.load is main-thread only; its bytes move into the job.
        if (catch error = load_embedded(self, entry)) { fail_entry(self, entry, error); }
    }
    entry.cost = (source.kind == SourceKind.BYTES ? entry.key.data.len : 0) + entry.encoded;
    charge(self, entry.cost);
    if (entry.phase == Phase.LOADING)
    {
        entry.queued = true;
        entry.queued_seq = ++self.seq;
        dispatch(self);
    }
    flush_changes(self);
    return state_of(entry);
}

fn void? load_embedded(Cache* cache, Entry* entry) @private
{
    if (!cache.source.registry) return assets::MISSING~;
    assets::Blob blob = cache.source.load(&cache.blobs, (String)entry.key.data)!;
    defer (void)blob.release();
    usz size = blob.size()!;
    if (!size) return image::INVALID_IMAGE~;
    if (size > cache.limits.encoded) return image::CAPACITY~;
    char[] copy = mem::new_array(char, (sz)size);
    if (catch error = blob.copy_bytes(copy)) { mem::free(copy); return error~; }
    entry.pending = copy;
    entry.encoded = size;
}

// Pinned get: no LRU touch, no admission. NOT_CACHED when absent.
fn LoadState? Cache.peek(&self, ImageSource source)
{
    cache_ok(self)!;
    if (source.kind == SourceKind.OWNER) return { .phase = Phase.READY, .image = source.owner.clone()! };
    if (source.kind == SourceKind.BYTES && source.bytes.len > self.limits.encoded) return NOT_CACHED~;
    char[] data = source_data(source);
    int found = find(self, source.kind, key_hash(source.kind, data), data);
    if (found < 0) return NOT_CACHED~;
    return state_of(&self.entries[found]);
}

fn void charge(Cache* cache, usz amount) @private
{
    cache.statistics.bytes += amount;
    if (cache.statistics.bytes > cache.statistics.peak_bytes) cache.statistics.peak_bytes = cache.statistics.bytes;
}
fn void refund(Cache* cache, usz amount) @private
{
    cache.statistics.bytes = amount > cache.statistics.bytes ? 0 : cache.statistics.bytes - amount;
}

fn void fail_entry(Cache* cache, Entry* entry, fault error) @private
{
    orphan_job(cache, entry);
    if (entry.pending.len) mem::free(entry.pending);
    entry.pending = {};
    refund(cache, entry.encoded);
    entry.cost -= entry.encoded < entry.cost ? entry.encoded : entry.cost;
    entry.encoded = 0;
    entry.queued = false;
    entry.phase = Phase.FAILED;
    entry.error = error;
    bump(&cache.statistics.failed);
    cache.changed = true;
}

// Main thread: adopt a finished decode into its entry.
fn void complete_entry(Cache* cache, Entry* entry, JobResult* result, fault error) @private
{
    if (error) { fail_entry(cache, entry, error); return; }
    usz decoded = 0;
    foreach (frame : result.decoded.frames) decoded += frame.pixels.len;
    refund(cache, entry.encoded);
    entry.cost -= entry.encoded;
    entry.encoded = 0;
    if (cache.policy == Policy.RETAIN_ALL && cache.statistics.bytes + decoded > cache.limits.bytes)
    {
        bump(&cache.statistics.rejected);
        fail_entry(cache, entry, image::CAPACITY);
        return;
    }
    image::Owner? owner = image::publish(cache.images, &result.decoded);
    if (catch failure = owner) { fail_entry(cache, entry, failure); return; }
    entry.image = owner;
    entry.phase = Phase.READY;
    entry.cost += decoded;
    charge(cache, decoded);
    bump(&cache.statistics.completed);
    cache.changed = true;
    // Byte cap only: entry-count overruns were counted at admission.
    if (cache.policy == Policy.LRU && cache.statistics.bytes > cache.limits.bytes)
    {
        if (make_room(cache, false, (int)(entry - cache.entries.ptr))) bump(&cache.statistics.overruns);
    }
}

// Pinned has no deadline. Entries LOADING longer than deadline_ms (from
// admission) fail TIMED_OUT; their job is asked to stop and its result, if
// any, is dropped when it ends.
fn void expire(Cache* cache) @private
{
    ulong now = cache.clock();
    foreach (&entry : cache.entries)
    {
        if (!entry.used || entry.phase != Phase.LOADING || now < entry.started) continue;
        if (now - entry.started < cache.limits.deadline_ms) continue;
        fail_entry(cache, entry, TIMED_OUT);
        bump(&cache.statistics.timed_out);
    }
}

fn int oldest_queued(Cache* cache) @private
{
    int best = -1;
    foreach (i, &entry : cache.entries)
    {
        if (!entry.used || !entry.queued) continue;
        if (best < 0 || entry.queued_seq < cache.entries[best].queued_seq) best = (int)i;
    }
    return best;
}
fn uint queued_count(Cache* cache) @private
{
    uint total = 0;
    foreach (&entry : cache.entries) if (entry.used && entry.queued) total++;
    return total;
}

// LRU victim: oldest stamp among entries not used this frame.
fn int victim(Cache* cache, int protect) @private
{
    int best = -1;
    foreach (i, &entry : cache.entries)
    {
        if (!entry.used || (int)i == protect || entry.frame == cache.epoch) continue;
        if (best < 0 || entry.stamp < cache.entries[best].stamp) best = (int)i;
    }
    return best;
}

fn bool over(Cache* cache, bool incoming) @private
{
    return cache.count + (incoming ? 1 : 0) > cache.limits.entries || cache.statistics.bytes > cache.limits.bytes;
}

// Evicts least-recently-used entries not used this frame until under the
// caps. Returns true when still over: the caller counts the overrun once its
// admission really happens; end_frame trims it.
fn bool make_room(Cache* cache, bool incoming, int protect) @private
{
    while (over(cache, incoming))
    {
        int index = victim(cache, protect);
        if (index < 0) return true;
        drop_entry(cache, &cache.entries[index]);
        bump(&cache.statistics.evictions);
    }
    return false;
}

// No invalidate: evicted entries were not used this frame and callers of
// remove/clear re-request on their next frame. An orphaned job's encoded
// bytes leave the charge here although the job frees them only when it ends
// (bounded by the in-flight cap times the encoded cap).
fn void drop_entry(Cache* cache, Entry* entry) @private
{
    if (entry.phase == Phase.LOADING) bump(&cache.statistics.cancelled);
    orphan_job(cache, entry);
    if (entry.image.registry) (void)entry.image.release();
    if (entry.pending.len) mem::free(entry.pending);
    refund(cache, entry.cost);
    entry.key.dispose();
    *entry = {};
    cache.count--;
}

fn void flush_changes(Cache* cache) @private
{
    if (!cache.changed) return;
    cache.changed = false;
    (void)cache.app.invalidate();
}

fn void pump_locked(Cache* cache) @private
{
    harvest(cache);
    expire(cache);
    dispatch(cache);
    flush_changes(cache);
    kick_waiting(cache);
}

// Ends a cache operation; runs a collector poll that arrived while busy.
fn void end_busy(Cache* cache) @private
{
    cache.busy = false;
    if (!cache.collect_pending || cache.closed) return;
    cache.collect_pending = false;
    cache.busy = true;
    pump_locked(cache);
    cache.busy = false;
}

// Starts loads other caches on this App queued behind the App job cap
// (design D3). Only caches on this thread are in the table.
fn void kick_waiting(Cache* cache) @private
{
    if (!cache.app_jobs) return;
    foreach (entry : registered)
    {
        Cache* other = entry.cache;
        if (cache.app_jobs.load() >= APP_IN_FLIGHT) return;
        if (!other || other == cache || other.closed || other.busy || other.app_jobs != cache.app_jobs) continue;
        if (!queued_count(other)) continue;
        other.busy = true;
        dispatch(other);
        flush_changes(other);
        end_busy(other);
    }
}

// Collects finished jobs, applies the deadline and starts queued loads. The
// collector task calls this on every job completion; frames may call it too.
fn void? Cache.pump(&self)
{
    cache_ok(self)!;
    self.busy = true;
    defer end_busy(self);
    pump_locked(self);
}

// Ends a frame: entries used in it become evictable; LRU trims overruns.
fn void? Cache.end_frame(&self)
{
    cache_ok(self)!;
    self.busy = true;
    defer end_busy(self);
    self.epoch++;
    if (self.policy == Policy.LRU) (void)make_room(self, false, -1);
    flush_changes(self);
}

// Removes one entry; a running job is cancelled and its result dropped.
fn bool? Cache.remove(&self, ImageSource source)
{
    cache_ok(self)!;
    if (source.kind == SourceKind.OWNER) return false;
    char[] data = source_data(source);
    if (source.kind == SourceKind.BYTES && data.len > self.limits.encoded) return false;
    int found = find(self, source.kind, key_hash(source.kind, data), data);
    if (found < 0) return false;
    self.busy = true;
    defer end_busy(self);
    drop_entry(self, &self.entries[found]);
    flush_changes(self);
    return true;
}

fn void? Cache.clear(&self)
{
    cache_ok(self)!;
    self.busy = true;
    defer end_busy(self);
    foreach (&entry : self.entries) if (entry.used) drop_entry(self, entry);
    flush_changes(self);
}

fn uint? Cache.len(&self) { cache_ok(self)!; return self.count; }
fn bool? Cache.is_empty(&self) { cache_ok(self)!; return !self.count; }
fn CacheStats? Cache.stats(&self)
{
    cache_ok(self)!;
    CacheStats value = self.statistics;
    value.entries = self.count;
    value.in_flight = self.active_jobs;
    value.queued = queued_count(self);
    return value;
}

// Cancels and releases every job, entry and pin; never publishes afterwards.
// Joins the App's decode thread when this is its last cache: a decoder stuck
// in a native call blocks close. Idempotent.
fn void? Cache.close(&self)
{
    if (self.anchor && self.closed) return;
    cache_ok(self)!;
    self.busy = true;
    foreach (&job : self.jobs)
    {
        if (!job.active) continue;
        job.shared.cancel.request();
        (void)job.task.release();
        release_shared(job.shared);
        *job = {};
    }
    self.active_jobs = 0;
    // Jobs that already ended freed App job slots: start other caches' loads.
    kick_waiting(self);
    foreach (&entry : self.entries)
    {
        if (!entry.used) continue;
        entry.job = 0;
        drop_entry(self, entry);
    }
    mem::free(self.entries);
    self.entries = {};
    if (self.collector.token.app) (void)self.collector.release();
    self.collector = {};
    if (self.decoder_held) release_decoder(self.app, self.app_identity);
    self.decoder_held = false;
    self.decoder = {};
    self.app_jobs = null;
    if (self.source.registry) (void)self.source.release();
    (void)self.blobs.close();
    if (self.root.len) mem::free(self.root);
    self.root = {};
    registered[self.slot - 1] = {};
    self.busy = false;
    self.closed = true;
}
