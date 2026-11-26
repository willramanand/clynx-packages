// W3B step 1: thread-agnostic decode seam (decode_pixels + publish), limits
// checked before allocation, cooperative cancel, SVG bytes at density 2.
module decode_pixels_checks;
import image @public, image_fixtures, ownership, gpui @public, gpui::background @public, gpui::tasks, platform;
import std::core::mem::allocator, std::thread, std::atomic, std::io, libc;
alias Task = tasks::Task{image::Decoded};
alias Flag = tasks::Task{uint};
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("DECODE PIXELS CHECK FAILED: %s", message); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch err = #expression) return err == expected;
    return false;
}
fn void put32(char[] bytes, sz at, uint value)
{
    bytes[at] = (char)(value >> 24); bytes[at + 1] = (char)(value >> 16); bytes[at + 2] = (char)(value >> 8); bytes[at + 3] = (char)value;
}
uint rng_state;
fn uint next_random() { rng_state ^= rng_state << 13; rng_state ^= rng_state >> 17; rng_state ^= rng_state << 5; return rng_state; }
// Random spec-valid QOI op stream (no consecutive identical INDEX, runs within
// remaining pixels); runs_only builds a large cheap stream for cancel timing.
fn char[] qoi_stream(uint width, uint height, uint seed, bool initial_run = true, bool runs_only = false)
{
    rng_state = seed | 1;
    sz remaining = (sz)width * height;
    char[] buffer = mem::new_array(char, remaining * 5 + 22);
    defer mem::free(buffer);
    buffer[0] = 'q'; buffer[1] = 'o'; buffer[2] = 'i'; buffer[3] = 'f';
    put32(buffer, 4, width); put32(buffer, 8, height); buffer[12] = 4; buffer[13] = 0;
    sz at = 14;
    uint previous = 256;
    bool first = true;
    while (remaining)
    {
        uint op = runs_only ? 5 : next_random() % 6;
        if (first && !initial_run && op == 5) op = 0;
        first = false;
        uint random = next_random();
        sz pixels = 1;
        switch (op)
        {
            case 0: buffer[at++] = 254; for (sz i = 0; i < 3; i++) buffer[at++] = (char)next_random();
            case 1: buffer[at++] = 255; for (sz i = 0; i < 4; i++) buffer[at++] = (char)next_random();
            case 2:
                uint tag = random % 64;
                if (tag == previous) tag = (tag + 1) % 64;
                buffer[at++] = (char)tag;
            case 3: buffer[at++] = (char)(0x40 | (random & 63));
            case 4: buffer[at++] = (char)(0x80 | (random & 63)); buffer[at++] = (char)next_random();
            default:
                sz cap = remaining < 62 ? remaining : 62;
                pixels = runs_only ? cap : 1 + (sz)random % cap;
                buffer[at++] = (char)(0xC0 | (pixels - 1));
        }
        previous = buffer[at - 1 - (op == 4 ? 1 : 0) - (op == 0 ? 3 : 0) - (op == 1 ? 4 : 0)];
        remaining -= pixels;
    }
    for (sz i = 0; i < 7; i++) buffer[at++] = 0;
    buffer[at++] = 1;
    char[] result = mem::new_array(char, at);
    foreach (i, &byte : result) *byte = buffer[i];
    return result;
}
fn void same_owner(image::Owner expected, image::Owner actual, String name)
{
    uint count = expected.frame_count()!!;
    check(actual.frame_count()!! == count && actual.density()!! == expected.density()!!, "Frame count and density identical");
    for (uint frame = 0; frame < count; frame++)
    {
        image::Size size = expected.size(frame)!!;
        image::Size other = actual.size(frame)!!;
        image::Delay delay = expected.delay(frame)!!;
        image::Delay other_delay = actual.delay(frame)!!;
        check(size.width == other.width && size.height == other.height, "Frame size identical");
        check(delay.numerator_ms == other_delay.numerator_ms && delay.denominator == other_delay.denominator, "Frame delay identical");
        sz length = (sz)size.width * size.height * 4;
        char[] left = mem::new_array(char, length); defer mem::free(left);
        char[] right = mem::new_array(char, length); defer mem::free(right);
        (void)expected.copy_rgba(left, frame)!!; (void)actual.copy_rgba(right, frame)!!;
        foreach (i, byte : left)
        {
            if (byte == right[i]) continue;
            io::eprintfn("%s frame %d byte %d: decode %d, publish %d", name, frame, i, byte, right[i]);
            check(false, "Published decode_pixels RGBA byte-identical to decode()");
        }
    }
}
// decode() == publish(decode_pixels()); decode_pixels output matches pixel for
// pixel before publication; publish adopts (clears) the Decoded value.
fn void byte_identical(String name, char[] bytes, bool native = false)
{
    image::Registry registry; registry.init()!!;
    defer registry.close()!!;
    if (native && !platform::capabilities().native_image_decode)
    {
        check(@fault_is(image::decode(&registry, bytes), image::UNSUPPORTED_FORMAT) &&
            @fault_is(image::decode_pixels(bytes), image::UNSUPPORTED_FORMAT), "Absent native backend rejects identically on both paths");
        return;
    }
    image::Owner expected = image::decode(&registry, bytes)!!;
    defer expected.release()!!;
    image::Decoded decoded = image::decode_pixels(bytes)!!;
    check(decoded.frames.len == expected.frame_count()!! && decoded.density == 1, "Decoded frame count and density match");
    foreach (i, frame : decoded.frames)
    {
        char[] pixels = mem::new_array(char, frame.pixels.len); defer mem::free(pixels);
        check(expected.copy_rgba(pixels, (uint)i)!! == frame.pixels.len, "Decoded frame length matches decode()");
        foreach (j, byte : pixels) check(byte == frame.pixels[j], "Unpublished decode_pixels frame byte-identical to decode()");
    }
    // Legacy publication oracle: pre-seam decode copied single-frame rasters
    // through rgba() and codec frames through from_frames().
    image::Owner legacy = decoded.frames.len == 1 && !gif_or_webp(bytes)
        ? image::rgba(&registry, decoded.frames[0].size.width, decoded.frames[0].size.height, decoded.frames[0].pixels)!!
        : image::from_frames(&registry, decoded.frames)!!;
    defer legacy.release()!!;
    image::Owner actual = image::publish(&registry, &decoded)!!;
    defer actual.release()!!;
    check(!decoded.frames.len && !decoded.density, "publish adopts Decoded frames and clears the caller value");
    same_owner(legacy, actual, name);
    same_owner(expected, actual, name);
}
fn bool gif_or_webp(char[] bytes) => bytes[0] == 'G' || bytes[0] == 'R';
// Independent oracle for native rasters: fixture pixels generated outside C3.
fn void matches_fixture(image_fixtures::Case test)
{
    if (!platform::capabilities().native_image_decode) return;
    image::Decoded value = image::decode_pixels(test.encoded)!!;
    defer value.dispose();
    check(value.frames[0].size.width == test.width && value.frames[0].size.height == test.height && value.frames[0].pixels.len == test.pixels.len, "Native fixture size");
    foreach (i, byte : test.pixels) check(value.frames[0].pixels[i] == byte, "Native decode_pixels matches independent fixture pixels");
}
fn bool rejects_without_alloc(char[] bytes, image::Limits limits, fault expected, image::Cancel* cancel = null)
{
    TrackingAllocator tracker; tracker.init(mem);
    defer tracker.free();
    bool rejected;
    mem::@scoped(&tracker) { rejected = @fault_is(image::decode_pixels(bytes, limits, cancel), expected); };
    return rejected && tracker.total_allocation_count() == 0;
}
fn sz allocations(char[] bytes, image::Limits limits)
{
    TrackingAllocator tracker; tracker.init(mem);
    defer tracker.free();
    mem::@scoped(&tracker)
    {
        image::Decoded value = image::decode_pixels(bytes, limits)!!;
        value.dispose();
    };
    return tracker.total_allocation_count();
}
// Deterministic cancel at every checkpoint via the thread-local hook: each
// cancelled run returns CANCELLED at exactly that poll with no live C3
// allocation left (partial frames/rows freed); the run past the last
// checkpoint succeeds. Returns the checkpoint count.
fn uint cancel_sweep(String name, char[] bytes)
{
    for (uint at = 1; ; at++)
    {
        check(at < 10_000, "Cancel sweep terminates");
        image::Cancel cancel;
        TrackingAllocator tracker; tracker.init(mem);
        bool cancelled;
        image::cancel_at_poll = at;
        mem::@scoped(&tracker)
        {
            image::Decoded? value = image::decode_pixels(bytes, {}, &cancel);
            if (catch error = value)
            {
                if (error != image::CANCELLED) io::eprintfn("%s cancel at %d: %s", name, at, error);
                check(error == image::CANCELLED, "Hooked checkpoint reports CANCELLED");
                cancelled = true;
            }
            else
            {
                value.dispose();
            }
        };
        image::cancel_at_poll = 0;
        if (cancelled)
        {
            check(cancel.poll_count() == at, "Decoder stops at the hooked checkpoint");
            check(tracker.allocation_count() == 0, "Cancelled decode frees every partial C3 allocation");
        }
        tracker.free();
        if (!cancelled) return at - 1;
    }
}
struct Job { char[] bytes; image::Cancel* cancel; uint cancel_at; }
uint main_thread;
Atomic{uint} worker_thread;
fn void? decode_job(background::Context{Job, image::Decoded} context)
{
    Job job = context.read()!;
    worker_thread.store(platform::thread_id());
    image::Decoded value = image::decode_pixels(job.bytes, {}, job.cancel)!;
    context.complete_adopt(&value)!;
}
// Result: 1 cancelled, 2 other fault, 0 ran to completion.
fn void? cancel_job(background::Context{Job, uint} context)
{
    Job job = context.read()!;
    image::cancel_at_poll = job.cancel_at;
    image::Decoded? value = image::decode_pixels(job.bytes, {}, job.cancel);
    image::cancel_at_poll = 0;
    if (catch error = value) { context.complete(error == image::CANCELLED ? 1 : 2)!; return; }
    value.dispose();
    context.complete(0)!;
}
fn void finish(gpui::App* app, Task task)
{
    for (uint i = 0; i < 64 && !task.is_finished()!!; i++) { (void)app.wait_background(5000)!!; app.flush()!!; }
    check(task.is_finished()!!, "Decode job finished");
}
fn void finish_flag(gpui::App* app, Flag task)
{
    for (uint i = 0; i < 64 && !task.is_finished()!!; i++) { (void)app.wait_background(5000)!!; app.flush()!!; }
    check(task.is_finished()!!, "Cancel job finished");
}
const String SVG_SMALL = "\xEF\xBB\xBF \r\n\t<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"10\" height=\"6\"><rect width=\"10\" height=\"6\" fill=\"#ff0000\" fill-opacity=\"0.5\"/></svg>";
const String SVG_WIDE = "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"10000\" height=\"5000\"><rect width=\"10000\" height=\"5000\" fill=\"#00ff00\"/></svg>";
const String SVG_TALL = "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"3000\" height=\"9000\"><rect width=\"3000\" height=\"9000\" fill=\"#0000ff\"/></svg>";
const String SVG_SQUARE = "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"2215\" height=\"2215\"><rect width=\"2215\" height=\"2215\" fill=\"#808080\"/></svg>";
fn void run()
{
    main_thread = platform::thread_id();
    char[] gif = $embed("../data/images/animation/disposal.gif");
    char[] webp = $embed("../data/images/animation/partial.webp");
    char[] png = image_fixtures::CASES[0].encoded;
    char[] jpeg = image_fixtures::CASES[image_fixtures::CASES.len - 2].encoded;
    char[] qoi_small = qoi_stream(64, 8, 7);
    defer mem::free(qoi_small);

    // byte_identical_vs_decode_{png,jpeg,qoi,gif,webp}
    byte_identical("png", png, true);
    byte_identical("jpeg", jpeg, true);
    byte_identical("qoi", qoi_small);
    byte_identical("gif", gif);
    byte_identical("webp", webp);
    foreach (test : image_fixtures::CASES) matches_fixture(test);
    // Failed publication leaves ownership with the caller (no adoption, no
    // identity, no double free on dispose).
    {
        image::Registry registry; registry.init()!!;
        image::Owner[64] owners;
        foreach (&owner : owners) *owner = image::decode(&registry, qoi_small)!!;
        image::Decoded value = image::decode_pixels(gif)!!;
        ulong identity = image::next_image_identity;
        check(@fault_is(image::publish(&registry, &value), ownership::CAPACITY) && value.frames.len == 4 &&
            value.frames[3].pixels.len == 8 && image::next_image_identity == identity, "Failed publish keeps frames caller-owned and reserves no identity");
        value.dispose();
        check(@fault_is(image::publish(&registry, null), image::INVALID_FRAME) && @fault_is(image::publish(&registry, &value), image::INVALID_FRAME), "publish rejects null and empty Decoded");
        foreach (&owner : owners) owner.release()!!;
        // Identity exhaustion: 4 frames need 4 identities, only 2 remain.
        value = image::decode_pixels(gif)!!;
        image::next_image_identity = ulong::max - 1;
        check(@fault_is(image::publish(&registry, &value), image::IDENTITY_EXHAUSTED) && value.frames.len == 4 &&
            value.frames[3].pixels.len == 8 && image::next_image_identity == ulong::max - 1, "IDENTITY_EXHAUSTED publish keeps frames caller-owned");
        image::next_image_identity = identity;
        image::Owner late = image::publish(&registry, &value)!!;
        check(!value.frames.len && image::next_image_identity == identity + 4, "Same Decoded publishes after identities recover");
        late.release()!!;
        registry.close()!!;
    }
    io::printn("decode_pixels: byte_identical_vs_decode_{png,jpeg,qoi,gif,webp} passed");

    // runs_on_dedicated_thread: decode on a gpui Dedicated worker, publish on main.
    {
        gpui::App* app = mem::new(gpui::App); app.init()!!;
        gpui::Dedicated session = gpui::open_dedicated(app)!!;
        image::Registry registry; registry.init()!!;
        char[][5] inputs = {qoi_small, gif, webp, (char[])SVG_SMALL, png};
        uint count = platform::capabilities().native_image_decode ? 5 : 4;
        for (uint i = 0; i < count; i++)
        {
            worker_thread.store(0);
            Task task = background::spawn_on{Job, image::Decoded}(session, {.bytes = inputs[i]}, &decode_job)!!;
            finish(app, task);
            image::Decoded value = task.take_result()!!;
            task.release()!!;
            uint thread = worker_thread.load();
            check(thread && thread != main_thread && thread == session.status()!!.thread, "decode_pixels ran on the dedicated worker thread");
            image::Owner published = image::publish(&registry, &value)!!;
            image::Owner local = image::decode(&registry, inputs[i])!!;
            same_owner(local, published, "dedicated");
            published.release()!!; local.release()!!;
        }
        registry.close()!!;
        session.release()!!;
        app.close()!!; mem::free(app);
    }
    io::printn("decode_pixels: runs_on_dedicated_thread passed");

    // rejects_before_alloc_{dims,frames,bytes}: zero C3 heap allocations on the
    // decoding thread before the limit fault (tracking allocator scoped there).
    check(allocations(qoi_small, {}) > 0 && allocations(gif, {}) > 0, "Tracking allocator observes accepted decodes (positive control)");
    check(rejects_without_alloc(qoi_small, {.max_dimension = 32}, image::CAPACITY), "dims: QOI over max_dimension rejects before allocation");
    check(rejects_without_alloc(png, {.max_dimension = 8}, image::CAPACITY), "dims: PNG IHDR over max_dimension rejects before backend/allocation");
    check(rejects_without_alloc(gif, {.max_dimension = 1}, image::CAPACITY), "dims: GIF over max_dimension rejects before frame allocation");
    check(rejects_without_alloc((char[])SVG_WIDE, {.max_pixel_bytes = 1024}, image::CAPACITY), "bytes: SVG raster over pixel budget rejects before raster allocation");
    {
        char[] huge = mem::new_array(char, qoi_small.len); defer mem::free(huge);
        foreach (i, byte : qoi_small) huge[i] = byte;
        put32(huge, 4, image::MAX_DIMENSION + 1);
        check(rejects_without_alloc(huge, {}, image::INVALID_IMAGE), "dims: hard 4096 ceiling rejects before allocation");
    }
    {
        // A loose limit must not lift the SVG clamp past the hard 4096 ceiling.
        image::Decoded loose = image::decode_pixels((char[])SVG_WIDE, {.max_dimension = 1 << 20, .max_pixel_bytes = usz::max, .max_encoded = usz::max})!!;
        check(loose.frames[0].size.width == 4096 && loose.frames[0].size.height == 2048, "dims: limits cannot loosen the hard 4096 ceiling");
        loose.dispose();
    }
    check(rejects_without_alloc(gif, {.max_frames = 3}, image::CAPACITY), "frames: GIF frame count over max_frames rejects before frame allocation");
    check(allocations(gif, {.max_frames = 4}) > 0 && allocations(gif, {.max_pixel_bytes = 2 * 1 * 4 * 4}) > 0, "frames/bytes: exact GIF budgets accepted");
    check(rejects_without_alloc(qoi_small, {.max_encoded = qoi_small.len - 1}, image::CAPACITY), "bytes: encoded size over max_encoded rejects before parse");
    check(rejects_without_alloc(qoi_small, {.max_pixel_bytes = 64 * 8 * 4 - 1}, image::CAPACITY), "bytes: QOI pixel bytes over budget rejects before allocation");
    check(allocations(qoi_small, {.max_pixel_bytes = 64 * 8 * 4}) > 0, "bytes: exact pixel budget accepted");
    check(rejects_without_alloc(gif, {.max_pixel_bytes = 2 * 1 * 4 * 4 - 1}, image::CAPACITY), "bytes: GIF total frame bytes over budget rejects before allocation");
    io::printn("decode_pixels: rejects_before_alloc_{dims,frames,bytes} passed");

    // cancel_stops_qoi
    {
        image::Cancel cancel; cancel.request();
        check(rejects_without_alloc(qoi_small, {}, image::CANCELLED, &cancel), "Pre-requested cancel stops before allocation");
        image::Cancel rows;
        image::Decoded value = image::decode_pixels(qoi_small, {}, &rows)!!; value.dispose();
        check(rows.poll_count() >= 8 && !rows.requested(), "QOI polls Cancel at least once per output row");
        // 1 entry + 1 pre-allocation + 8 rows; every one cancels cleanly.
        check(cancel_sweep("qoi", qoi_small) == 10, "QOI: entry, pre-allocation and every row are cancel checkpoints");
        char[] big = qoi_stream(4096, 4096, 3, true, true);
        defer mem::free(big);
        gpui::App* app = mem::new(gpui::App); app.init()!!;
        gpui::Dedicated session = gpui::open_dedicated(app)!!;
        image::Cancel stop;
        // Cancel lands on the worker at checkpoint 100 = row 98 of 4096.
        Flag task = background::spawn_on{Job, uint}(session, {.bytes = big, .cancel = &stop, .cancel_at = 100}, &cancel_job)!!;
        finish_flag(app, task);
        uint outcome = task.take_result()!!;
        check(outcome == 1, "Cancel mid-decode on a Dedicated worker returns CANCELLED");
        check(stop.poll_count() == 100, "QOI stops at the row checkpoint where cancel lands");
        check(image::cancel_at_poll == 0, "Cancel hook is thread-local to the worker");
        task.release()!!; session.release()!!; app.close()!!; mem::free(app);
    }
    // Codec frames, SVG stages and (native) WIC stages: deterministic cancel
    // at each checkpoint with partial-frame cleanup.
    check(cancel_sweep("gif", gif) == 7, "GIF: entry, pre-open, pre-allocation and 4 per-frame checkpoints");
    check(cancel_sweep("webp", webp) == 5, "WebP: entry, pre-open, pre-allocation and 2 per-frame checkpoints");
    check(cancel_sweep("svg", (char[])SVG_SMALL) == 4, "SVG: entry, pre-open, pre-raster and post-raster checkpoints");
    if (platform::capabilities().native_image_decode)
    {
        check(cancel_sweep("png", png) == 6 && cancel_sweep("jpeg", jpeg) == 6, "WIC: entry, pre-backend, post-size, pre-copy, post-copy and adoption checkpoints");
    }
    io::printn("decode_pixels: cancel_stops_qoi passed");

    // svg_bytes_density2_clamped_4096
    {
        image::Registry registry; registry.init()!!;
        image::Decoded small = image::decode_pixels((char[])SVG_SMALL)!!;
        check(small.density == 2 && small.frames.len == 1 && small.frames[0].size.width == 20 && small.frames[0].size.height == 12,
            "SVG bytes after BOM/whitespace raster at 2x intrinsic with density 2");
        char[] corner = small.frames[0].pixels[:4];
        check(corner[0] == 255 && corner[1] == 0 && corner[2] == 0 && corner[3] >= 127 && corner[3] <= 128, "SVG raster is straight alpha (not premultiplied)");
        image::Owner owner = image::publish(&registry, &small)!!;
        check(owner.density()!! == 2 && owner.size()!!.width == 20, "Published resource carries density 2");
        owner.release()!!;
        image::Decoded wide = image::decode_pixels((char[])SVG_WIDE)!!;
        check(wide.density == 2 && wide.frames[0].size.width == 4096 && wide.frames[0].size.height == 2048, "Wide SVG clamps proportionally to 4096");
        wide.dispose();
        image::Decoded tall = image::decode_pixels((char[])SVG_TALL)!!;
        check(tall.frames[0].size.width == 1365 && tall.frames[0].size.height == 4096, "Tall SVG clamps proportionally to 4096 (truncating short side)");
        tall.dispose();
        image::Decoded square = image::decode_pixels((char[])SVG_SQUARE)!!;
        check(square.frames[0].size.width == 4096 && square.frames[0].size.height == 4096, "Square SVG over the limit stays square at 4096x4096");
        square.dispose();
        image::Decoded limited = image::decode_pixels((char[])SVG_WIDE, {.max_dimension = 512})!!;
        check(limited.frames[0].size.width == 512 && limited.frames[0].size.height == 256, "SVG clamp follows a tighter max_dimension");
        limited.dispose();
        image::Owner raster = image::decode(&registry, qoi_small)!!;
        check(raster.density()!! == 1, "Raster resources default to density 1");
        raster.release()!!;
        check(@fault_is(image::decode_pixels((char[])"  hello"), image::UNSUPPORTED_FORMAT), "Text without '<' is not routed to SVG");
        check(@fault_is(image::decode_pixels((char[])"<svg"), image::INVALID_IMAGE), "Malformed SVG bytes reject as invalid image");
        registry.close()!!;
    }
    io::printn("decode_pixels: svg_bytes_density2_clamped_4096 passed");
    io::printn("Decode pixels checks passed: byte identity x5 formats, dedicated-thread decode, limits before allocation, deterministic cancel at every checkpoint, SVG density 2 clamp");
}
