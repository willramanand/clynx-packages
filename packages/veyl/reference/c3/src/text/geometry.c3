module text;
import text::backend @public, text::geometry, platform, std::math;
alias Caret = geometry::Caret;
alias TextHit = geometry::Hit;
alias Regions = geometry::Regions;
fn void? geometry_admission(Atlas* atlas, String value, float size) @private
{
    valid(value, size)!;
    if (atlas.thread != platform::thread_id()) return WRONG_THREAD~;
}
fn Caret? Atlas.caret(&self, String value, float size, uint byte_offset, Font font={},LineOptions options={})
{
    geometry_admission(self, value, size)!; options=options.canonical()!;
    font=canonical_font(font)!;
    backend::Layout layout;
    defer layout.close();
    if (!layout.open_font(value, size, font)) return TEXT_FAILED~;
    if (!layout.configure(value,options)) return TEXT_FAILED~;
    Caret caret;
    if (!layout.caret(value, byte_offset, &caret)) return INVALID_TEXT~;
    if (!math::is_finite(caret.x) || !math::is_finite(caret.y) || !math::is_finite(caret.height) || caret.height <= 0) return TEXT_FAILED~;
    return caret;
}
fn TextHit? Atlas.hit_text(&self, String value, float size, float x, float y, Font font={},LineOptions options={})
{
    geometry_admission(self, value, size)!; options=options.canonical()!;
    font=canonical_font(font)!;
    if (!math::is_finite(x) || !math::is_finite(y)) return INVALID_TEXT~;
    backend::Layout layout;
    defer layout.close();
    if (!layout.open_font(value, size, font)) return TEXT_FAILED~;
    if (!layout.configure(value,options)) return TEXT_FAILED~;
    TextHit hit;
    if (!layout.hit(value, x, y, &hit)) return TEXT_FAILED~;
    return hit;
}
fn Regions? Atlas.selection_regions(&self, String value, float size, uint start, uint end, Font font={},LineOptions options={})
{
    geometry_admission(self, value, size)!; options=options.canonical()!;
    font=canonical_font(font)!;
    if (start > end) return INVALID_TEXT~;
    backend::Layout layout;
    defer layout.close();
    if (!layout.open_font(value, size, font)) return TEXT_FAILED~;
    if (!layout.configure(value,options)) return TEXT_FAILED~;
    Regions regions;
    if (!layout.regions(value, start, end, &regions) || regions.count > regions.storage.len) return INVALID_TEXT~;
    foreach (region : regions.storage[:regions.count])
    {
        if (!math::is_finite(region.x) || !math::is_finite(region.y) || !math::is_finite(region.width) ||
            !math::is_finite(region.height) || region.width < 0 || region.height < 0) return TEXT_FAILED~;
    }
    return regions;
}
