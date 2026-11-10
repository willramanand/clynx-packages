// Original C3 adapter to Windows DirectWrite; system code performs shaping.
module text;
import text::native @public, platform::raw @public, std::math;
alias n = module text::native;
excuse { INVALID_TEXT, TEXT_FULL, TEXT_FAILED, WRONG_THREAD }
const WIDTH = 2048;
const HEIGHT = 1024;
const MAX_TEXT = 2048;
struct Run { float width, height; uint x, y, pixel_width, pixel_height; float offset_x, offset_y; }
struct CachedRun { Run run; sz offset, length; uint font_size; }
struct Atlas
{
    char[WIDTH * HEIGHT] pixels;
    char[4096] strings;
    CachedRun[64] cache;
    sz count, string_count;
    uint x, y, shelf_height, thread;
}
fn void? Atlas.reset(&self)
{
    uint thread = raw::thread_id();
    if (self.thread && self.thread != thread) return WRONG_THREAD~;
    self.thread = thread;
    self.pixels = {};
    self.pixels[0] = 255; // solid quads sample this permanent opaque texel
    self.count = 0; self.string_count = 0;
    self.x = 1; self.y = 1; self.shelf_height = 0;
}
fn void? valid(String value, uint size)
{
    if (!size || size > 128 || value.len > MAX_TEXT) return INVALID_TEXT~;
    foreach (c : value) if (c < 32 || c == 127) return INVALID_TEXT~;
    if (!value.len) return;
    // MB_ERR_INVALID_CHARS rejects overlong encodings, surrogate encodings and
    // invalid scalars. Supplementary scalars become UTF16 surrogate pairs.
    if (!n::to_utf16(65001, 8, value.ptr, (int)value.len, null, 0)) return INVALID_TEXT~;
}
fn Run? Atlas.prepare(&self, String value, uint size)
{
    valid(value, size)!;
    if (self.thread != raw::thread_id()) return WRONG_THREAD~;
    if (!value.len) return {};
    foreach (entry : self.cache[:self.count])
    {
        if (entry.font_size == size && entry.length == value.len && (String)self.strings[entry.offset:entry.length] == value) return entry.run;
    }
    if (self.count == self.cache.len || value.len > self.strings.len - self.string_count) return TEXT_FULL~;
    ushort[MAX_TEXT] wide;
    int length = n::to_utf16(65001, 8, value.ptr, (int)value.len, &wide[0], MAX_TEXT);
    if (!length) return INVALID_TEXT~;
    n::Layout layout;
    defer layout.close();
    if (!layout.open(wide[:length], size)) return TEXT_FAILED~;
    float left = math::ceil(layout.overhang.left > 0 ? layout.overhang.left : 0) + 1;
    float top = math::ceil(layout.overhang.top > 0 ? layout.overhang.top : 0) + 1;
    float right = math::ceil(layout.overhang.right > 0 ? layout.overhang.right : 0) + 1;
    float bottom = math::ceil(layout.overhang.bottom > 0 ? layout.overhang.bottom : 0) + 1;
    float raster_width = math::ceil(layout.metrics.trailing_width + left + right);
    float raster_height = math::ceil(layout.metrics.height + top + bottom);
    if (!math::is_finite(raster_width) || !math::is_finite(raster_height) || raster_width < 1 || raster_height < 1 || raster_width > WIDTH || raster_height > HEIGHT) return TEXT_FULL~;
    uint width = (uint)raster_width;
    uint height = (uint)raster_height;
    uint x = self.x;
    uint y = self.y;
    uint shelf = self.shelf_height;
    if (x + width > WIDTH) { x = 0; y += shelf; shelf = 0; }
    if (y + height > HEIGHT) return TEXT_FULL~;
    char[] bitmap = mem::new_array(char, (sz)(width * height));
    defer mem::free(bitmap);
    if (!layout.raster(bitmap, width, height, left, top)) return TEXT_FAILED~;
    // Publish only after all fallible native work succeeds.
    for (uint row = 0; row < height; row++)
    {
        for (uint col = 0; col < width; col++) self.pixels[(y + row) * WIDTH + x + col] = bitmap[row * width + col];
    }
    Run run = {layout.metrics.trailing_width, layout.metrics.height, x, y, width, height, left, top};
    self.cache[self.count++] = {run, self.string_count, value.len, size};
    foreach (index, c : value) self.strings[self.string_count + index] = c;
    self.string_count += value.len;
    self.x = x + width; self.y = y; self.shelf_height = height > shelf ? height : shelf;
    return run;
}
fn char[] Atlas.data(&self) => self.pixels[..];
