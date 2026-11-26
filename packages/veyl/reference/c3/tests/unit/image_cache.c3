// W3B step 3: image cache + loader on CPU (no UI). Loads decode on the App's
// dedicated thread; completion is collected by the foreground collector task
// during App.flush. PATH loads use a fake files::Reader that can be gated.
module image_cache_checks;
import image_cache, image @public, gpui @public, assets, platform::files, platform::wake @public;
import std::atomic, std::io, libc;

fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("IMAGE CACHE CHECK FAILED: %s", message); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch err = #expression) return err == expected;
    return false;
}

// Spec-valid QOI made only of QOI_OP_RGBA ops; pixels returned for oracle.
struct Fixture { char[] encoded, pixels; uint width, height; }
fn Fixture fixture(uint width, uint height, uint seed)
{
    usz count = (usz)width * height;
    char[] pixels = mem::new_array(char, (sz)count * 4);
    foreach (i, &byte : pixels) *byte = (i % 4 == 3) ? 255 : (char)(((usz)i * 7 + (usz)seed * 31) & 0xFF);
    char[] encoded = mem::new_array(char, (sz)(14 + count * 5 + 8));
    encoded[0] = 'q'; encoded[1] = 'o'; encoded[2] = 'i'; encoded[3] = 'f';
    for (uint i = 0; i < 4; i++) { encoded[4 + i] = (char)(width >> (24 - 8 * i)); encoded[8 + i] = (char)(height >> (24 - 8 * i)); }
    encoded[12] = 4; encoded[13] = 0;
    usz at = 14;
    for (usz p = 0; p < count; p++)
    {
        encoded[at++] = 0xFF;
        for (usz c = 0; c < 4; c++) encoded[at++] = pixels[p * 4 + c];
    }
    for (usz i = 0; i < 7; i++) encoded[at++] = 0;
    encoded[at++] = 1;
    return { encoded, pixels, width, height };
}
fn void Fixture.free(&self) { mem::free(self.encoded); mem::free(self.pixels); *self = {}; }

// Fake reader: "C:\img\<digit>.qoi" -> fixtures[digit]. Optional gate holds
// the decode thread inside the read until the test releases it.
Fixture[4] fixtures;
wake::Signal entered, proceed;
Atomic{bool} gated;
Atomic{uint} reads, cancelled_reads;
// Start order of reads (one decode thread per App: start order = job order).
uint[64] order_log;
Atomic{uint} order_len;
fn char[]? fake_read(String path, String root, usz cap, image::Cancel* cancel, Allocator allocator)
{
    reads.add(1);
    uint logged = order_len.add(1);
    if (logged < order_log.len) order_log[logged] = path[^5] - '0';
    if (gated.load())
    {
        entered.set()!!;
        check(proceed.wait(5000)!!, "Gated read released");
    }
    if (catch error = image::poll_cancel(cancel)) { cancelled_reads.add(1); return error~; }
    uint index = path[^5] - '0';
    if (index >= fixtures.len) return files::NOT_FOUND~;
    char[] source = fixtures[index].encoded;
    if (source.len > cap) return files::TOO_LARGE~;
    char[] copy = alloc::new_array(allocator, char, source.len);
    foreach (i, byte : source) copy[i] = byte;
    return copy;
}
const String[4] PATHS = { "C:\\img\\0.qoi", "C:\\img\\1.qoi", "C:\\img\\2.qoi", "C:\\img\\3.qoi" };
fn image_cache::ImageSource at(uint index) => image_cache::path(PATHS[index]);

fn void arm_gate()
{
    entered.reset()!!; proceed.reset()!!; gated.store(true);
}
fn void open_gate() { gated.store(false); proceed.set()!!; }

ulong fake_now;
fn ulong fake_clock() => fake_now;

struct Rig { gpui::App* app; image::Registry images; image_cache::Cache cache; }
fn Rig* open(image_cache::CacheLimits limits = {}, image_cache::Policy policy = image_cache::Policy.LRU, assets::Source source = {})
{
    Rig* rig = mem::new(Rig);
    rig.app = mem::new(gpui::App); rig.app.init()!!;
    rig.images.init()!!;
    rig.cache.init(rig.app, &rig.images, source, limits, policy, { &fake_read })!!;
    return rig;
}
// A further cache on a rig's App (shares its decoder).
fn image_cache::Cache* open_more(Rig* rig, image_cache::CacheLimits limits = {})
{
    image_cache::Cache* cache = mem::new(image_cache::Cache);
    cache.init(rig.app, &rig.images, {}, limits, image_cache::Policy.LRU, { &fake_read })!!;
    return cache;
}
fn void close_more(image_cache::Cache* cache) { cache.close()!!; mem::free(cache); }
fn void close(Rig* rig)
{
    rig.cache.close()!!;
    rig.images.close()!!;
    rig.app.flush()!!;
    rig.app.close()!!;
    mem::free(rig.app); mem::free(rig);
}
fn image_cache::CacheStats stats(Rig* rig) => rig.cache.stats()!!;
// Drives the App until no job runs or waits; never calls the caches itself.
fn void settle_all(gpui::App* app, image_cache::Cache*[] caches)
{
    for (uint i = 0; i < 256; i++)
    {
        bool busy = false;
        foreach (cache : caches)
        {
            image_cache::CacheStats value = cache.stats()!!;
            if (value.in_flight || value.queued) busy = true;
        }
        if (!busy) return;
        // Effects queued by a collection (the next job's waiter) need a
        // flush before the background signal can matter.
        // No effect and no background signal in 5 s: queued loads with no
        // running job (nothing would ever start them).
        if (!app.effect_count) check(app.wait_background(5000)!!, "Cache settles without stalling");
        app.flush()!!;
    }
    check(false, "Cache settled");
}
fn void settle(Rig* rig)
{
    image_cache::Cache*[1] caches = { &rig.cache };
    settle_all(rig.app, caches[..]);
}
fn image_cache::Phase phase_in(image_cache::Cache* cache, image_cache::ImageSource source)
{
    image_cache::LoadState state = cache.peek(source)!!;
    if (state.image.registry) state.image.release()!!;
    return state.phase;
}
fn image_cache::Phase phase(Rig* rig, image_cache::ImageSource source) => phase_in(&rig.cache, source);
fn bool cached(Rig* rig, image_cache::ImageSource source)
{
    image_cache::LoadState? state = rig.cache.peek(source);
    if (catch error = state) { check(error == image_cache::NOT_CACHED, "Peek fails only NOT_CACHED"); return false; }
    if (state.image.registry) state.image.release()!!;
    return true;
}
fn void same_pixels(image::Owner owner, Fixture* expected, String message)
{
    image::Size size = owner.size()!!;
    check(size.width == expected.width && size.height == expected.height, message);
    char[] copy = mem::new_array(char, expected.pixels.len); defer mem::free(copy);
    check(owner.copy_rgba(copy)!! == expected.pixels.len, message);
    foreach (i, byte : copy) check(byte == expected.pixels[i], message);
}
fn void load_in(image_cache::Cache* cache, image_cache::ImageSource source)
{
    image_cache::LoadState state = cache.load(source)!!;
    if (state.image.registry) state.image.release()!!;
}
fn void load_ready(Rig* rig, image_cache::ImageSource source) => load_in(&rig.cache, source);

fn void load_pending_then_ready()
{
    Rig* rig = open();
    image_cache::LoadState state = rig.cache.load(image_cache::bytes(fixtures[0].encoded))!!;
    check(state.phase == image_cache::Phase.LOADING && !state.image.registry, "First load is pending (pinned None)");
    check(stats(rig).misses == 1 && stats(rig).loads == 1, "Miss dispatches one job");
    settle(rig);
    state = rig.cache.load(image_cache::bytes(fixtures[0].encoded))!!;
    check(state.phase == image_cache::Phase.READY && stats(rig).hits == 1, "Second load is a ready hit");
    same_pixels(state.image, &fixtures[0], "Ready image matches the encoded pixels");
    state.image.release()!!;
    state = rig.cache.load(at(1))!!;
    check(state.phase == image_cache::Phase.LOADING, "Path load pending");
    settle(rig);
    state = rig.cache.load(at(1))!!;
    check(state.phase == image_cache::Phase.READY, "Path load ready");
    same_pixels(state.image, &fixtures[1], "Path image matches its file");
    state.image.release()!!;
    check(rig.cache.len()!! == 2 && stats(rig).completed == 2, "Two entries completed");
    close(rig);
    io::printn("image_cache: load_pending_then_ready passed");
}

fn void exact_key_no_hash_collision()
{
    Rig* rig = open();
    image_cache::force_hash = 7;
    defer image_cache::force_hash = 0;
    check(fixtures[2].encoded.len == fixtures[3].encoded.len, "Colliding fixtures have equal length");
    load_ready(rig, image_cache::bytes(fixtures[2].encoded));
    settle(rig);
    image_cache::LoadState state = rig.cache.load(image_cache::bytes(fixtures[3].encoded))!!;
    check(state.phase == image_cache::Phase.LOADING && stats(rig).misses == 2, "Equal hash, different bytes is a miss");
    settle(rig);
    image_cache::LoadState first = rig.cache.load(image_cache::bytes(fixtures[2].encoded))!!;
    image_cache::LoadState second = rig.cache.load(image_cache::bytes(fixtures[3].encoded))!!;
    same_pixels(first.image, &fixtures[2], "First colliding key keeps its image");
    same_pixels(second.image, &fixtures[3], "Second colliding key gets its own image");
    first.image.release()!!; second.image.release()!!;
    load_ready(rig, image_cache::embedded("x.qoi"));
    check(rig.cache.len()!! == 3 && phase(rig, image_cache::embedded("x.qoi")) == image_cache::Phase.FAILED, "Same hash across kinds stays distinct");
    close(rig);
    io::printn("image_cache: exact_key_no_hash_collision passed");
}

fn void lru_evicts_oldest_not_this_frame()
{
    Rig* rig = open({ .entries = 2 });
    // Every entry used this frame: nothing is evicted, the overrun is counted.
    load_ready(rig, at(0)); load_ready(rig, at(1)); settle(rig);
    load_ready(rig, at(2)); settle(rig);
    check(rig.cache.len()!! == 3 && stats(rig).evictions == 0 && stats(rig).overruns == 1, "Entries used this frame are never evicted");
    rig.cache.end_frame()!!;
    check(rig.cache.len()!! == 2 && !cached(rig, at(0)) && cached(rig, at(1)) && cached(rig, at(2)), "end_frame trims the oldest");
    // Next frame: touch 1, then admit 3 -> evict 2 (oldest not used this frame).
    load_ready(rig, at(1));
    load_ready(rig, at(3)); settle(rig);
    check(rig.cache.len()!! == 2 && cached(rig, at(1)) && cached(rig, at(3)) && !cached(rig, at(2)), "Admission evicts LRU entry not used this frame");
    check(stats(rig).evictions == 2, "Evictions counted");
    close(rig);
    io::printn("image_cache: lru_evicts_oldest_not_this_frame passed");
}

fn void byte_cap_counts_frames()
{
    char[] gif = $embed("../data/images/animation/disposal.gif");
    image::Decoded decoded = image::decode_pixels(gif)!!;
    usz expected = 0;
    foreach (frame : decoded.frames) expected += frame.pixels.len;
    check(decoded.frames.len > 1, "Fixture is animated");
    decoded.dispose();
    Rig* rig = open();
    load_ready(rig, image_cache::bytes(gif)); settle(rig);
    check(phase(rig, image_cache::bytes(gif)) == image_cache::Phase.READY, "Animated image ready");
    check(stats(rig).bytes == expected + gif.len, "Byte charge = every frame + retained key copy");
    close(rig);
    // Cap fits the animation alone: the next admission evicts it.
    rig = open({ .bytes = expected + gif.len + 16 });
    load_ready(rig, image_cache::bytes(gif)); settle(rig);
    rig.cache.end_frame()!!;
    check(cached(rig, image_cache::bytes(gif)) && stats(rig).evictions == 0, "Animation fits the cap");
    load_ready(rig, at(0)); settle(rig);
    check(!cached(rig, image_cache::bytes(gif)) && cached(rig, at(0)) && stats(rig).evictions == 1, "Frames past the cap evict the animation");
    check(stats(rig).bytes <= expected + gif.len + 16, "Bytes back under the cap");
    close(rig);
    io::printn("image_cache: byte_cap_counts_frames passed");
}

fn void retain_all_capacity_fails_new()
{
    Rig* rig = open({ .entries = 2 }, image_cache::Policy.RETAIN_ALL);
    load_ready(rig, at(0)); load_ready(rig, at(1)); settle(rig);
    rig.cache.end_frame()!!;
    image_cache::LoadState state = rig.cache.load(at(2))!!;
    check(state.phase == image_cache::Phase.FAILED && state.error == image::CAPACITY, "Retain-all at entry cap fails the new load");
    check(rig.cache.len()!! == 2 && stats(rig).evictions == 0 && stats(rig).rejected == 1 && !cached(rig, at(2)), "Retain-all never evicts");
    check(phase(rig, at(0)) == image_cache::Phase.READY && phase(rig, at(1)) == image_cache::Phase.READY, "Retained entries intact");
    rig.cache.end_frame()!!;
    check(rig.cache.len()!! == 2, "end_frame never trims retain-all");
    close(rig);
    // Byte cap: the decode that would exceed it fails CAPACITY, unpublished.
    rig = open({ .bytes = 64 }, image_cache::Policy.RETAIN_ALL);
    ulong identity = image::next_image_identity;
    load_ready(rig, at(0)); settle(rig);
    state = rig.cache.load(at(0))!!;
    check(state.phase == image_cache::Phase.FAILED && state.error == image::CAPACITY && image::next_image_identity == identity, "Retain-all byte cap fails before publish");
    close(rig);
    io::printn("image_cache: retain_all_capacity_fails_new passed");
}

fn void in_flight_cap_queues()
{
    check(@fault_is(open_invalid({ .in_flight = 9 }), image_cache::INVALID_CACHE), "In-flight cap above 8 rejected");
    Rig* rig = open({ .in_flight = 1 });
    arm_gate();
    order_len.store(0);
    load_ready(rig, at(0)); load_ready(rig, at(1)); load_ready(rig, at(2));
    check(entered.wait(5000)!!, "First job entered the reader");
    image_cache::CacheStats value = stats(rig);
    check(value.in_flight == 1 && value.queued == 2 && value.loads == 1, "One job in flight, two queued");
    // Removing a queued load frees a lower slot; the later load reuses it
    // but still starts after the older queued one.
    check(rig.cache.remove(at(1))!!, "Queued load removed");
    load_ready(rig, at(3));
    open_gate();
    settle(rig);
    value = stats(rig);
    check(phase(rig, at(0)) == image_cache::Phase.READY && phase(rig, at(2)) == image_cache::Phase.READY && phase(rig, at(3)) == image_cache::Phase.READY, "Queued loads ready");
    check(value.loads == 3 && value.completed == 3 && !value.queued, "Queued loads start as slots free");
    check(order_len.load() == 3 && order_log[0] == 0 && order_log[1] == 2 && order_log[2] == 3, "Queued loads start oldest first");
    close(rig);
    io::printn("image_cache: in_flight_cap_queues passed");
}
fn void? open_invalid(image_cache::CacheLimits limits)
{
    gpui::App* app = mem::new(gpui::App); app.init()!!;
    image::Registry images; images.init()!!;
    image_cache::Cache cache;
    defer { images.close()!!; app.close()!!; mem::free(app); }
    cache.init(app, &images, {}, limits)!;
    cache.close()!!;
}

fn void deadline_marks_timed_out_and_drops_late_result()
{
    Rig* rig = open({ .deadline_ms = 100 });
    rig.cache.set_clock(&fake_clock)!!;
    fake_now = 1000;
    uint seen = cancelled_reads.load();
    arm_gate();
    load_ready(rig, at(0));
    check(entered.wait(5000)!!, "Job entered the reader");
    fake_now = 1099;
    rig.cache.pump()!!;
    check(phase(rig, at(0)) == image_cache::Phase.LOADING, "Still loading before the deadline");
    fake_now = 1100;
    rig.cache.pump()!!;
    image_cache::LoadState state = rig.cache.peek(at(0))!!;
    check(state.phase == image_cache::Phase.FAILED && state.error == image_cache::TIMED_OUT, "Deadline marks the entry timed out");
    check(stats(rig).timed_out == 1 && stats(rig).in_flight == 1, "Hung job keeps its slot until it ends");
    ulong identity = image::next_image_identity;
    open_gate();
    settle(rig);
    check(stats(rig).late_dropped == 1 && stats(rig).completed == 0 && image::next_image_identity == identity, "Late result dropped, never published");
    check(cancelled_reads.load() == seen + 1, "Job observed the cancel");
    check(phase(rig, at(0)) == image_cache::Phase.FAILED, "Timed-out entry stays failed");
    close(rig);
    io::printn("image_cache: deadline_marks_timed_out_and_drops_late_result passed");
}

fn void remove_cancels_job()
{
    Rig* rig = open();
    uint seen = cancelled_reads.load();
    arm_gate();
    load_ready(rig, at(0));
    check(entered.wait(5000)!!, "Job entered the reader");
    check(rig.cache.remove(at(0))!! && rig.cache.is_empty()!!, "Remove drops the loading entry");
    check(stats(rig).cancelled == 1 && !cached(rig, at(0)), "Remove counts a cancel");
    check(!rig.cache.remove(at(0))!!, "Second remove finds nothing");
    ulong identity = image::next_image_identity;
    open_gate();
    settle(rig);
    check(cancelled_reads.load() == seen + 1 && stats(rig).late_dropped == 1, "Running job cancelled and its result dropped");
    check(stats(rig).completed == 0 && image::next_image_identity == identity, "Removed load never publishes");
    // A fresh load after remove starts a new job.
    load_ready(rig, at(0)); settle(rig);
    check(phase(rig, at(0)) == image_cache::Phase.READY, "Reload after remove succeeds");
    rig.cache.clear()!!;
    check(rig.cache.is_empty()!! && !stats(rig).bytes, "Clear empties entries and bytes");
    close(rig);
    io::printn("image_cache: remove_cancels_job passed");
}

fn void close_with_pending_no_publish()
{
    Rig* rig = open();
    image_cache::Handle handle = rig.cache.handle();
    check(handle.get()!! == &rig.cache, "Handle resolves while open");
    arm_gate();
    load_ready(rig, at(0)); load_ready(rig, at(1));
    check(entered.wait(5000)!!, "Job entered the reader");
    ulong identity = image::next_image_identity;
    open_gate();
    // Close without collecting: finished and running jobs are both dropped.
    rig.cache.close()!!;
    rig.cache.close()!!;
    check(image::next_image_identity == identity, "Close never publishes");
    check(@fault_is(handle.get(), image_cache::STALE_CACHE), "Handle stale after close");
    check(@fault_is(rig.cache.load(at(0)), image_cache::CACHE_CLOSED), "Closed cache rejects loads");
    for (uint i = 0; i < 4; i++) rig.app.flush()!!;
    check(image::next_image_identity == identity, "Collector never publishes after close");
    rig.images.close()!!;
    rig.app.close()!!;
    mem::free(rig.app); mem::free(rig);
    io::printn("image_cache: close_with_pending_no_publish passed");
}

uint sink_calls;
gpui::ChangeKind sink_kind;
fn void sink(void* state, gpui::ChangeKind kind, gpui::EntityId entity, typeid global_type)
{
    sink_calls++; sink_kind = kind;
}
fn void invalidates_app_on_complete()
{
    Rig* rig = open();
    uint index = 0;
    rig.app.window_sinks[index] = { &sink_calls, &sink };
    load_ready(rig, image_cache::bytes(fixtures[1].encoded));
    check(!sink_calls, "Dispatch alone does not invalidate");
    // Only the App run loop: the collector harvests and invalidates.
    // Stops once the job is collected, so a missing invalidate fails fast.
    for (uint i = 0; i < 64 && !sink_calls && stats(rig).in_flight; i++)
    {
        if (!rig.app.effect_count) (void)rig.app.wait_background(5000)!!;
        rig.app.flush()!!;
    }
    check(sink_calls == 1 && sink_kind == gpui::ChangeKind.ALL, "Completion invalidates the App once");
    check(phase(rig, image_cache::bytes(fixtures[1].encoded)) == image_cache::Phase.READY, "Collected without a cache call");
    rig.app.window_sinks[index] = {};
    close(rig);
    io::printn("image_cache: invalidates_app_on_complete passed");
}

fn void stats_never_silent_overrun()
{
    Rig* rig = open({ .entries = 1 });
    load_ready(rig, at(0)); load_ready(rig, at(1));
    image_cache::CacheStats value = stats(rig);
    check(value.overruns == 1 && value.entries == 2 && !value.evictions, "Entry overrun counted and visible");
    // Hard ceiling (2x cap): the third load in the same frame is refused.
    image_cache::LoadState state = rig.cache.load(at(2))!!;
    check(state.phase == image_cache::Phase.FAILED && state.error == image::CAPACITY && stats(rig).rejected == 1, "Hard ceiling rejects, counted");
    check(stats(rig).overruns == 1, "Rejected load is not also an overrun");
    settle(rig);
    rig.cache.end_frame()!!;
    check(stats(rig).entries == 1 && stats(rig).evictions == 1, "end_frame trims the overrun");
    close(rig);
    rig = open({ .bytes = 64 });
    load_ready(rig, at(0)); settle(rig);
    value = stats(rig);
    check(value.overruns == 1 && value.bytes > 64 && value.peak_bytes >= value.bytes, "Byte overrun counted and visible");
    rig.cache.end_frame()!!;
    check(stats(rig).bytes <= 64 && !stats(rig).entries, "end_frame trims bytes");
    close(rig);
    // Oversized inputs are refused at the trust boundary, counted.
    rig = open({ .encoded = 32 });
    state = rig.cache.load(image_cache::bytes(fixtures[0].encoded))!!;
    check(state.phase == image_cache::Phase.FAILED && state.error == image::CAPACITY && stats(rig).rejected == 1 && !stats(rig).entries, "Over-cap bytes rejected before copy");
    state = rig.cache.load(image_cache::path("relative.qoi"))!!;
    check(state.phase == image_cache::Phase.FAILED && state.error == files::INVALID_PATH && stats(rig).rejected == 2, "Invalid path rejected before a job");
    close(rig);
    io::printn("image_cache: stats_never_silent_overrun passed");
}

fn void embedded_source_loads()
{
    assets::SourceRegistry* sources = mem::new(assets::SourceRegistry); sources.init()!!;
    Fixture big = fixture(8, 8, 5); defer big.free();
    assets::Item[2] items = { { "a.qoi", fixtures[0].encoded }, { "big.qoi", big.encoded } };
    assets::Source source = assets::memory(sources, items[..])!!;
    check(fixtures[0].encoded.len <= 200 && big.encoded.len > 200, "Fixture sizes straddle the encoded cap");
    Rig* rig = open({ .encoded = 200 }, image_cache::Policy.LRU, source);
    source.release()!!;
    image_cache::LoadState state = rig.cache.load(image_cache::embedded("a.qoi"))!!;
    check(state.phase == image_cache::Phase.LOADING, "Embedded load pending");
    settle(rig);
    state = rig.cache.load(image_cache::embedded("a.qoi"))!!;
    check(state.phase == image_cache::Phase.READY, "Embedded load ready");
    same_pixels(state.image, &fixtures[0], "Embedded image matches its blob");
    state.image.release()!!;
    state = rig.cache.load(image_cache::embedded("big.qoi"))!!;
    check(state.phase == image_cache::Phase.FAILED && state.error == image::CAPACITY && stats(rig).loads == 1, "Over-cap blob fails CAPACITY, no job");
    char[257] long_name;
    foreach (&byte : long_name) *byte = 'a';
    uint before = rig.cache.len()!!;
    state = rig.cache.load(image_cache::embedded((String)long_name[..]))!!;
    check(state.phase == image_cache::Phase.FAILED && state.error == assets::INVALID_NAME, "257-byte name fails INVALID_NAME");
    check(stats(rig).rejected == 1 && rig.cache.len()!! == before, "Long name rejected before caching");
    close(rig);
    sources.close()!!; mem::free(sources);
    io::printn("image_cache: embedded_source_loads passed");
}

fn void two_caches_share_decoder()
{
    Rig* rig = open();
    image_cache::Cache* other = open_more(rig);
    arm_gate();
    load_in(other, at(1));
    check(entered.wait(5000)!!, "B job entered the reader");
    entered.reset()!!;
    load_ready(rig, at(0));
    check(!entered.wait(200)!!, "A job waits behind B on the shared decode thread");
    check(stats(rig).in_flight == 1 && other.stats()!!.in_flight == 1, "Both caches have a job in flight");
    // Close A while B's job is gated: B keeps the lease.
    rig.cache.close()!!;
    open_gate();
    image_cache::Cache*[1] caches = { other };
    settle_all(rig.app, caches[..]);
    check(phase_in(other, at(1)) == image_cache::Phase.READY, "B completes after A closed");
    close_more(other);
    rig.images.close()!!;
    rig.app.flush()!!;
    rig.app.close()!!;
    mem::free(rig.app); mem::free(rig);
    io::printn("image_cache: two_caches_share_decoder passed");
}

fn void decoder_table_capacity()
{
    Rig*[9] rigs;
    foreach (&rig : rigs)
    {
        *rig = open();
        load_ready(*rig, image_cache::bytes(fixtures[0].encoded));
    }
    for (uint i = 0; i < 8; i++) check(stats(rigs[i]).loads == 1, "Eight Apps get a decoder");
    image_cache::LoadState state = rigs[8].cache.peek(image_cache::bytes(fixtures[0].encoded))!!;
    check(state.phase == image_cache::Phase.FAILED && state.error == image::CAPACITY && !stats(rigs[8]).loads, "Ninth App on the thread fails CAPACITY");
    foreach (rig : rigs) { settle(rig); close(rig); }
    io::printn("image_cache: decoder_table_capacity passed");
}

fn void app_in_flight_cap_shared()
{
    Rig* rig = open({ .in_flight = 4 });
    image_cache::Cache*[3] caches = { &rig.cache, open_more(rig, { .in_flight = 4 }), open_more(rig, { .in_flight = 4 }) };
    arm_gate();
    foreach (cache : caches) for (uint i = 0; i < 4; i++) load_in(cache, at(i));
    check(entered.wait(5000)!!, "First job entered the reader");
    uint in_flight = 0;
    uint queued = 0;
    foreach (cache : caches) { image_cache::CacheStats value = cache.stats()!!; in_flight += value.in_flight; queued += value.queued; }
    check(in_flight == image_cache::APP_IN_FLIGHT && queued == 12 - image_cache::APP_IN_FLIGHT, "App cap holds jobs across caches");
    open_gate();
    settle_all(rig.app, caches[..]);
    foreach (cache : caches)
    {
        image_cache::CacheStats value = cache.stats()!!;
        check(value.loads == 4 && value.completed == 4 && !value.queued && !value.in_flight, "Every queued load completes");
        for (uint i = 0; i < 4; i++) check(phase_in(cache, at(i)) == image_cache::Phase.READY, "Shared-cap load ready");
    }
    close_more(caches[1]); close_more(caches[2]);
    close(rig);
    io::printn("image_cache: app_in_flight_cap_shared passed");
}

fn void run()
{
    entered = wake::open()!!; proceed = wake::open()!!;
    defer { entered.close(); proceed.close(); }
    fixtures[0] = fixture(8, 4, 1); fixtures[1] = fixture(3, 5, 2); fixtures[2] = fixture(4, 4, 3); fixtures[3] = fixture(4, 4, 4);
    defer foreach (&value : fixtures) value.free();
    load_pending_then_ready();
    exact_key_no_hash_collision();
    lru_evicts_oldest_not_this_frame();
    byte_cap_counts_frames();
    retain_all_capacity_fails_new();
    in_flight_cap_queues();
    deadline_marks_timed_out_and_drops_late_result();
    remove_cancels_job();
    close_with_pending_no_publish();
    invalidates_app_on_complete();
    stats_never_silent_overrun();
    embedded_source_loads();
    two_caches_share_decoder();
    decoder_table_capacity();
    app_in_flight_cap_shared();
}
