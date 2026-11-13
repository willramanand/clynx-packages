// Thread-agnostic decode seam: encoded bytes -> owned straight-alpha sRGB RGBA8
// frames. decode_pixels never touches a Registry, image identity or other
// main-thread state; publish adopts the frames on the registry thread.
// Each format sits behind decode_<fmt>_pixels(bytes, Limits, Cancel*) with one
// contract: check Limits before allocating output, emit straight-alpha sRGB
// RGBA8, poll Cancel per row/chunk/frame where the decoder exposes one.
module image;
import std::atomic, std::math, svg, svg::backend @public, image::codec @public;

// Zero fields mean the hard ceiling. Non-zero fields only tighten the ceilings
// (MAX_DIMENSION, FRAME_LIMIT, MAX_FRAME_BYTES total pixels, MAX_ENCODED).
struct Limits { uint max_dimension, max_frames; sz max_pixel_bytes, max_encoded; }
// Shared between a requesting thread and one decoding thread. Requests are
// sticky; polls counts decoder checkpoints for diagnostics.
struct Cancel { Atomic{bool} flag; Atomic{uint} polls; }
// Owns every frame's pixels until publish adopts them or dispose frees them.
// Ordinary assignment aliases; dispose or publish exactly one alias.
struct Decoded { Frame[] frames; uint density; }

const uint MAX_DENSITY = 4;
const uint SVG_DENSITY = 2;

macro @tighten(value, hard) @private => !value || value > hard ? hard : value;
fn Limits Limits.effective(self)
{
    return {
        .max_dimension = @tighten(self.max_dimension, (uint)MAX_DIMENSION),
        .max_frames = @tighten(self.max_frames, (uint)FRAME_LIMIT),
        .max_pixel_bytes = @tighten(self.max_pixel_bytes, (sz)MAX_FRAME_BYTES),
        .max_encoded = @tighten(self.max_encoded, (sz)MAX_ENCODED),
    };
}
fn void Cancel.request(&self) => self.flag.store(true);
fn bool Cancel.requested(&self) => self.flag.load();
fn uint Cancel.poll_count(&self) => self.polls.load();
// Decoder checkpoint; a null token never cancels.
fn void? poll_cancel(Cancel* cancel)
{
    if (!cancel) return;
    cancel.polls.add(1);
    if (cancel.flag.load()) return CANCELLED~;
}
fn void Decoded.dispose(&self)
{
    foreach (frame : self.frames) mem::free(frame.pixels);
    mem::free(self.frames);
    *self = {};
}
// Single-frame result; adopts pixels only on success.
fn Decoded? single_frame(uint width, uint height, char[] pixels, uint density = 1) @private
{
    if (pixels.len != (sz)width * height * CHANNELS) return DECODE_FAILED~;
    Frame[] frames = mem::new_array(Frame, 1);
    frames[0] = {{width, height}, {100, 1}, pixels};
    return {frames, density};
}
// Raster magic wins; otherwise "<" after an optional UTF-8 BOM and XML
// whitespace selects the SVG backend.
fn sz svg_start(char[] bytes) @private
{
    sz at = bytes.len >= 3 && bytes[0] == 0xEF && bytes[1] == 0xBB && bytes[2] == 0xBF ? 3 : 0;
    while (at < bytes.len && (bytes[at] == ' ' || bytes[at] == '\t' || bytes[at] == '\n' || bytes[at] == '\r')) at++;
    return at < bytes.len && bytes[at] == '<' ? at : -1;
}
fn fault svg_fault(fault error) @private
{
    if (error == svg::CAPACITY) return CAPACITY;
    if (error == svg::UNSUPPORTED_SVG) return UNSUPPORTED_FORMAT;
    if (error == svg::INVALID_SVG) return INVALID_IMAGE;
    if (error == CANCELLED) return CANCELLED;
    return DECODE_FAILED;
}
// Pinned GPUI renders image SVG bytes at intrinsic size x2 and clamps both
// sides by one proportional scale, truncating to whole pixels. Here the clamp
// is the effective max_dimension (4096 by default) instead of pinned 8192.
fn Size? svg_raster_size(float width, float height, uint limit) @private
{
    double w = (double)width * SVG_DENSITY;
    double h = (double)height * SVG_DENSITY;
    if (!math::is_finite(w) || !math::is_finite(h) || w <= 0 || h <= 0) return INVALID_IMAGE~;
    double scale = math::min(math::min((double)limit / w, (double)limit / h), 1.0);
    // The clamped long side lands exactly on the limit (no float drift below).
    bool wide = w >= h;
    w *= scale; h *= scale;
    if (scale < 1.0) { if (wide) { w = limit; } else { h = limit; } }
    if (w < 1 || h < 1 || w > limit || h > limit) return INVALID_IMAGE~;
    return {(uint)w, (uint)h};
}
fn Decoded? decode_svg_pixels(char[] bytes, Limits limits, Cancel* cancel) @private
{
    sz start = svg_start(bytes);
    if (start < 0) return UNSUPPORTED_FORMAT~;
    // Strip only the BOM; whitespace before the root stays valid XML.
    char[] text = bytes.len >= 3 && bytes[0] == 0xEF && bytes[1] == 0xBB && bytes[2] == 0xBF ? bytes[3..] : bytes;
    if (text.len > svg::MAX_BYTES) return CAPACITY~;
    poll_cancel(cancel)!;
    backend::Vector vector;
    defer vector.close();
    if (catch error = vector.open((String)text)) return svg_fault(error)~;
    Size size = svg_raster_size(vector.width, vector.height, limits.max_dimension)!;
    if ((sz)size.width * size.height * CHANNELS > limits.max_pixel_bytes) return CAPACITY~;
    poll_cancel(cancel)!;
    char[]? raster = vector.raster(size.width, size.height, 0);
    if (catch error = raster) return svg_fault(error)~;
    char[] pixels = raster;
    defer catch mem::free(pixels);
    poll_cancel(cancel)!;
    return single_frame(size.width, size.height, pixels, SVG_DENSITY);
}
// Pure and thread-agnostic: no Registry, identity or main-thread state.
fn Decoded? decode_pixels(char[] bytes, Limits limits = {}, Cancel* cancel = null)
{
    Limits bound = limits.effective();
    if (bytes.len < 4 || bytes.len > MAX_ENCODED) return INVALID_IMAGE~;
    if (bytes.len > bound.max_encoded) return CAPACITY~;
    poll_cancel(cancel)!;
    if (bytes[0] == 'q' && bytes[1] == 'o' && bytes[2] == 'i' && bytes[3] == 'f') return decode_qoi_pixels(bytes, bound, cancel);
    if ((bytes[0] == 'G' && bytes[1] == 'I' && bytes[2] == 'F') || (bytes[0] == 'R' && bytes[1] == 'I' && bytes[2] == 'F' && bytes[3] == 'F'))
    {
        return codec::decode_pixels(bytes, bound, cancel);
    }
    if (bytes[0] == 137 && bytes[1] == 'P' && bytes[2] == 'N' && bytes[3] == 'G') return decode_png_pixels(bytes, bound, cancel);
    if (bytes[0] == 255 && bytes[1] == 216 && bytes[2] == 255) return decode_jpeg_pixels(bytes, bound, cancel);
    if (svg_start(bytes) >= 0) return decode_svg_pixels(bytes, bound, cancel);
    return UNSUPPORTED_FORMAT~;
}
// Main thread. Adopts decoded pixels without copying. On success *decoded is
// cleared; on failure it still owns its frames and the caller disposes it.
fn Owner? publish(Registry* registry, Decoded* decoded)
{
    registry_ok(registry)!;
    if (!decoded) return INVALID_FRAME~;
    Frame[] frames = decoded.frames;
    if (!frames.len || frames.len > FRAME_LIMIT || !decoded.density || decoded.density > MAX_DENSITY) return INVALID_FRAME~;
    sz bytes = 0;
    foreach (frame : frames)
    {
        if (!frame.size.width || !frame.size.height || frame.size.width > MAX_DIMENSION || frame.size.height > MAX_DIMENSION ||
            !frame.delay.valid() || frame.pixels.len != (sz)frame.size.width * frame.size.height * CHANNELS) return INVALID_FRAME~;
        if (frame.pixels.len > MAX_FRAME_BYTES - bytes) return CAPACITY~;
        bytes += frame.pixels.len;
    }
    if ((ulong)frames.len > ulong::max - next_image_identity) return IDENTITY_EXHAUSTED~;
    Resource candidate = {.size = frames[0].size, .delay = frames[0].delay, .thread = registry.thread,
        .identity = next_image_identity, .density = decoded.density, .pixels = frames[0].pixels};
    if (frames.len > 1)
    {
        candidate.frames = mem::new_array(Frame, frames.len - 1);
        foreach (i, frame : frames[1..]) candidate.frames[i] = frame;
    }
    RawOwner? token = registry.leases.new(candidate);
    if (catch error = token)
    {
        // Pixels remain owned by *decoded; drop only the adoption table.
        mem::free(candidate.frames);
        return error~;
    }
    next_image_identity += (ulong)frames.len;
    mem::free(frames);
    *decoded = {};
    return {registry, token};
}
