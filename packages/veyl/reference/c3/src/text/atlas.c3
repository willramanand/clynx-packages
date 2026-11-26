// Portable frame atlas. The selected text backend performs shaping/rasterization.
module text;
import text::backend @public, text::unicode, platform, std::math;
alias n = module text::backend;
excuse { INVALID_TEXT, TEXT_FULL, TEXT_FAILED, WRONG_THREAD, ATLAS_EPOCH_EXHAUSTED }
const WIDTH = 2048;
const HEIGHT = 1024;
const MAX_TEXT = 2048;
struct Run { float width, height; uint x, y, pixel_width, pixel_height; float offset_x, offset_y; uint span; float raster_scale; }
struct CachedRun { Run run; sz offset, length; float font_size; uint start, span; bool region; Font font; FontRuns runs; LineOptions options; LineBoundaries boundaries; }
struct Atlas
{
    char[WIDTH * HEIGHT] pixels;
    char[4096] strings;
    CachedRun[64] cache;
    StyledCache[8] styled_cache;
    WrappedCache[8] wrapped_cache;
    WrappedStyledCache[8] wrapped_styled_cache;
    ParagraphCache[8] paragraph_cache;
    ColorStorage colors;
    GlyphAtlasStorage glyphs;
    sz paragraph_count;
    sz wrapped_styled_count;
    sz wrapped_count;
    sz styled_count;
    sz count, string_count;
    uint x, y, shelf_height, thread;
    float raster_density; // Zero is the legacy/default1px per logical unit.
    ulong reset_serial;
}
fn void? Atlas.reset(&self)
{
    uint thread = platform::thread_id();
    if (self.thread && self.thread != thread) return WRONG_THREAD~;
    if (self.reset_serial==ulong::max) return ATLAS_EPOCH_EXHAUSTED~;
    glyph_reset_preflight(self)!;
    color_reset(self)!;
    glyph_reset_commit(self);
    self.thread = thread;
    self.pixels = {};
    self.pixels[0] = 255; // solid quads sample this permanent opaque texel
    self.count = 0; self.string_count = 0;
    self.styled_count=0;
    self.wrapped_count=0;
    self.wrapped_styled_count=0;
    self.paragraph_count=0;
    self.x = 1; self.y = 1; self.shelf_height = 0;
    self.reset_serial++;
}
fn void? valid(String value, float size)
{
    if (!math::is_finite(size) || size<=0 || size > 128 || value.len > MAX_TEXT) return INVALID_TEXT~;
    if (!value.len) return;
    if (!unicode::single_line(value)) return INVALID_TEXT~;
}
fn Run? prepare(Atlas* self, String value, float size, uint start, uint requested_span, bool region, Font font,FontRuns runs={},LineOptions options={},n::Layout* retained=null,LineBoundaries boundaries={}) @private
{
    valid(value, size)!; options=options.canonical()!;
    valid_boundaries(value,boundaries)!;
    if (boundaries.count && !retained) return INVALID_TEXT~;
    font=canonical_font(font)!;
    if (runs.count) runs=runs.canonical(value)!;
    if (self.thread != platform::thread_id()) return WRONG_THREAD~;
    if (!value.len) return {.height=options.height};
    if (region && !requested_span) return INVALID_TEXT~;
    sz string_offset = -1;
    foreach (entry : self.cache[:self.count])
    {
        if (entry.length != value.len || (String)self.strings[entry.offset:entry.length] != value) continue;
        string_offset = entry.offset;
        if (entry.font_size == size && same_font(entry.font,font) && same_runs(entry.runs,runs) && same_options(entry.options,options) && same_boundaries(entry.boundaries,boundaries) && entry.region == region && entry.start == start && entry.span == requested_span) return entry.run;
    }
    if (self.count == self.cache.len || (string_offset < 0 && value.len > self.strings.len - self.string_count)) return TEXT_FULL~;
    n::Layout owned; defer owned.close();
    n::Layout* layout=retained ? retained : &owned;
    if (!retained)
    {
        if (runs.count ? !layout.open_runs(value,size,runs) : !layout.open_font(value, size, font)) return TEXT_FAILED~;
        if (!layout.configure(value,options)) return TEXT_FAILED~;
    }
    float density=self.raster_scale();
    float left = (math::ceil(math::max(0.0f,layout.overhang.left)*density)+1)/density;
    float top = (math::ceil(math::max(0.0f,layout.overhang.top)*density)+1)/density;
    float right = (math::ceil(math::max(0.0f,layout.overhang.right)*density)+1)/density;
    float bottom = (math::ceil(math::max(0.0f,layout.overhang.bottom)*density)+1)/density;
    float raster_width = math::ceil((layout.metrics.trailing_width + left + right)*density);
    uint span = 0;
    if (region)
    {
        if ((float)start > math::ceil(layout.metrics.trailing_width + right)) return INVALID_TEXT~;
        float available = (float)WIDTH/density - left - right;
        if (!math::is_finite(available) || available < 1) return TEXT_FULL~;
        span = requested_span > (uint)available ? (uint)available : requested_span;
        raster_width = math::ceil(((float)span + left + right)*density);
    }
    float raster_height = math::ceil((layout.metrics.height + top + bottom)*density);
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
    if (!layout.raster(bitmap, width, height, left - (float)start, top,density)) return TEXT_FAILED~;
    // Publish only after all fallible native work succeeds.
    for (uint row = 0; row < height; row++)
    {
        for (uint col = 0; col < width; col++) self.pixels[(y + row) * WIDTH + x + col] = bitmap[row * width + col];
    }
    Run run = {layout.metrics.trailing_width, layout.metrics.height, x, y, width, height, left - (float)start, top, span,density};
    if (string_offset < 0)
    {
        string_offset = self.string_count;
        foreach (index, c : value) self.strings[self.string_count + index] = c;
        self.string_count += value.len;
    }
    self.cache[self.count++] = {run, string_offset, value.len, size, start, requested_span, region,font,runs,options,boundaries};
    self.x = x + width; self.y = y; self.shelf_height = height > shelf ? height : shelf;
    return run;
}
fn Run? Atlas.prepare(&self, String value, float size, Font font={},LineOptions options={}) => prepare(self, value, size, 0, 0, false,font,{},options);
fn Run? Atlas.prepare_region(&self, String value, float size, uint start, uint span, Font font={},LineOptions options={}) => prepare(self, value, size, start, span, true,font,{},options);
fn Run? Atlas.prepare_runs(&self,String value,float size,FontRun[] runs,LineOptions options={})
    => prepare(self,value,size,0,0,false,{},font_runs(value,runs)!,options);
fn Run? Atlas.prepare_runs_region(&self,String value,float size,uint start,uint span,FontRun[] runs,LineOptions options={})
    => prepare(self,value,size,start,span,true,{},font_runs(value,runs)!,options);
fn Run? Atlas.measure_runs(&self,String value,float size,FontRun[] runs,LineOptions options={})
{
    valid(value,size)!; options=options.canonical()!; FontRuns selected=font_runs(value,runs)!;
    if (self.thread != platform::thread_id()) return WRONG_THREAD~;
    n::Layout layout; defer layout.close();
    if (!layout.open_runs(value,size,selected)) return TEXT_FAILED~;
    if (!layout.configure(value,options)) return TEXT_FAILED~;
    return {.width=layout.metrics.trailing_width,.height=layout.metrics.height};
}
fn Run? Atlas.measure(&self, String value, float size, Font font={},LineOptions options={})
{
    valid(value, size)!; options=options.canonical()!;
    font=canonical_font(font)!;
    if (self.thread != platform::thread_id()) return WRONG_THREAD~;
    n::Layout layout;
    defer layout.close();
    if (!layout.open_font(value, size, font)) return TEXT_FAILED~;
    if (!layout.configure(value,options)) return TEXT_FAILED~;
    return {.width = layout.metrics.trailing_width, .height = layout.metrics.height};
}
fn char[] Atlas.data(&self) => self.pixels[..];
