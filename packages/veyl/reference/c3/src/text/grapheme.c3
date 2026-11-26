// Original C3 implementation of Unicode17 UAX29r47 extended grapheme rules.
// Property data: Unicode, Inc.; third_party/unicode/LICENSE.txt.
module text::grapheme;
import text::unicode, text::grapheme::data @public;
alias Property = data::Property;
alias Indic = data::Indic;
excuse { INVALID_TEXT, CAPACITY, INVALID_BOUNDARY }
const LIMIT = 2048;
struct Boundaries { uint[LIMIT + 1] offsets; uint count; }
struct Scan { uint regional; bool ep_chain, emoji_zwj, indic_consonant, indic_linker; }
fn Property property(uint scalar) @private
{
    sz low = 0;
    sz high = data::GCB.len;
    while (low < high)
    {
        sz mid = (low + high) / 2;
        data::Range range = data::GCB[mid];
        if (scalar < range.first) { high = mid; }
        else if (scalar > range.last) { low = mid + 1; }
        else { return range.value; }
    }
    return Property.OTHER;
}
fn Indic indic(uint scalar) @private
{
    sz low = 0;
    sz high = data::INCB.len;
    while (low < high)
    {
        sz mid = (low + high) / 2;
        data::IndicRange range = data::INCB[mid];
        if (scalar < range.first) { high = mid; }
        else if (scalar > range.last) { low = mid + 1; }
        else { return range.value; }
    }
    return Indic.NONE;
}
fn bool pictographic(uint scalar) @private
{
    sz low = 0;
    sz high = data::EP.len;
    while (low < high)
    {
        sz mid = (low + high) / 2;
        data::Interval range = data::EP[mid];
        if (scalar < range.first) { high = mid; }
        else if (scalar > range.last) { low = mid + 1; }
        else { return true; }
    }
    return false;
}
fn uint scalar(String value, uint* cursor) @private
{
    uint first = value[(*cursor)++];
    if (first < 128) return first;
    uint length = first < 0xe0 ? 2 : first < 0xf0 ? 3 : 4;
    uint result = first & (length == 2 ? 31 : length == 3 ? 15 : 7);
    for (uint i = 1; i < length; i++) result = (result << 6) | ((uint)value[(*cursor)++] & 63);
    return result;
}
fn bool control(Property value) @private => value == Property.CR || value == Property.LF || value == Property.CONTROL;
fn Boundaries? boundaries(String value)
{
    if (value.len > LIMIT) return CAPACITY~;
    if (!unicode::valid_utf8(value)) return INVALID_TEXT~;
    Boundaries result;
    result.offsets[0] = 0; result.count = 1;
    if (!value.len) return result;
    Scan state;
    Property previous = Property.OTHER;
    bool first = true;
    uint cursor = 0;
    while ((sz)cursor < value.len)
    {
        uint offset = cursor;
        uint codepoint = scalar(value, &cursor);
        Property current = property(codepoint);
        Indic conjunct = indic(codepoint);
        bool emoji = pictographic(codepoint);
        bool split = !first;
        if (!first)
        {
            if (previous == Property.CR && current == Property.LF) { split = false; } // GB3
            else if (control(previous) || control(current)) { split = true; } // GB4/5
            else if (previous == Property.L && (current == Property.L || current == Property.V || current == Property.LV || current == Property.LVT)) { split = false; }
            else if ((previous == Property.LV || previous == Property.V) && (current == Property.V || current == Property.T)) { split = false; }
            else if ((previous == Property.LVT || previous == Property.T) && current == Property.T) { split = false; }
            else if (current == Property.EXTEND || current == Property.ZWJ || current == Property.SPACING_MARK || previous == Property.PREPEND) { split = false; }
            else if (conjunct == Indic.CONSONANT && state.indic_consonant && state.indic_linker) { split = false; } // GB9c
            else if (previous == Property.ZWJ && state.emoji_zwj && emoji) { split = false; } // GB11
            else if (previous == Property.RI && current == Property.RI && state.regional % 2 == 1) { split = false; }
        }
        if (split) result.offsets[result.count++] = offset;
        state.regional = current == Property.RI ? state.regional + 1 : 0;
        state.emoji_zwj = current == Property.ZWJ && state.ep_chain;
        state.ep_chain = emoji || (current == Property.EXTEND && state.ep_chain);
        if (conjunct == Indic.CONSONANT) { state.indic_consonant = true; state.indic_linker = false; }
        else if (state.indic_consonant && (conjunct == Indic.EXTEND || conjunct == Indic.LINKER))
        {
            if (conjunct == Indic.LINKER) state.indic_linker = true;
        }
        else { state.indic_consonant = false; state.indic_linker = false; }
        previous = current; first = false;
    }
    result.offsets[result.count++] = (uint)value.len;
    return result;
}
fn bool Boundaries.contains(&self, uint offset)
{
    if (!self.count || self.count > LIMIT + 1) return false;
    for (uint i = 0; i < self.count; i++) if (self.offsets[i] == offset) return true;
    return false;
}
fn uint? Boundaries.floor(&self, uint offset)
{
    if (!self.count || self.count > LIMIT + 1 || offset > self.offsets[self.count - 1]) return INVALID_BOUNDARY~;
    uint result = 0;
    for (uint i = 0; i < self.count && self.offsets[i] <= offset; i++) result = self.offsets[i];
    return result;
}
fn uint? Boundaries.ceil(&self, uint offset)
{
    if (!self.count || self.count > LIMIT + 1) return INVALID_BOUNDARY~;
    for (uint i = 0; i < self.count; i++) if (self.offsets[i] >= offset) return self.offsets[i];
    return INVALID_BOUNDARY~;
}
