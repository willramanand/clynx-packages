// Physical ordering of primary carets in a shaped single line. The selection
// model stores byte offsets without bidi affinity: dual physical positions for
// one logical boundary are not represented. Equal-X carets use byte order.
module text;
import text::backend @public, text::grapheme, std::math;
fn float? visual_x(backend::Layout* layout, String value, uint offset) @private
{
    Caret position;
    if (!layout.caret(value, offset, &position)) return TEXT_FAILED~;
    if (!math::is_finite(position.x) || !math::is_finite(position.y) ||
        !math::is_finite(position.height) || position.height <= 0) return TEXT_FAILED~;
    return position.x;
}
fn bool visual_before(float x, uint offset, float other_x, uint other_offset) @private =>
    x < other_x || (x == other_x && offset < other_offset);
// Collapse an unextended selection to its physical endpoint, otherwise move to
// the adjacent grapheme primary caret. One temporary backend layout is opened;
// all queries and native cleanup finish before the copied byte offset returns.
fn uint? Atlas.visual_offset(&self, String value, float size, uint anchor, uint caret,
    bool forward, bool extend = false, Font font = {}, LineOptions options = {})
{
    geometry_admission(self, value, size)!;
    options = options.canonical()!; font = canonical_font(font)!;
    grapheme::Boundaries stops = grapheme::boundaries(value)!;
    if (!stops.contains(anchor) || !stops.contains(caret)) return INVALID_TEXT~;
    if (!value.len) return 0;
    backend::Layout layout; defer layout.close();
    if (!layout.open_font(value, size, font) || !layout.configure(value, options)) return TEXT_FAILED~;
    float current_x = visual_x(&layout, value, caret)!;
    if (!extend && anchor != caret)
    {
        float anchor_x = visual_x(&layout, value, anchor)!;
        bool first = visual_before(anchor_x, anchor, current_x, caret);
        return forward ? (first ? caret : anchor) : (first ? anchor : caret);
    }
    uint result = caret; float result_x = current_x; bool found;
    foreach (offset : stops.offsets[:stops.count])
    {
        if (offset == caret) continue;
        float x = visual_x(&layout, value, offset)!;
        bool eligible = forward ? visual_before(current_x, caret, x, offset) : visual_before(x, offset, current_x, caret);
        if (!eligible) continue;
        if (!found || (forward ? visual_before(x, offset, result_x, result) : visual_before(result_x, result, x, offset)))
        { result = offset; result_x = x; found = true; }
    }
    return result;
}
