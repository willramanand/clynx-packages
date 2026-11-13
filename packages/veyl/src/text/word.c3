// Original single-line editor policy over the pinned Unicode17 properties in
// identifier.c3. Word classes are identifiers (Alphabetic/Number/underscore),
// whitespace, and punctuation/symbols. This is not UAX29 word segmentation or
// locale-specific dictionary breaking. Every stop is an extended grapheme edge.
module text::editing;
import text::unicode, text::grapheme;
enum WordClass @private { IDENTIFIER, SPACE, SYMBOL }
fn WordClass word_class(String value, uint offset) @private
{
    uint first = value[offset++];
    uint scalar = first;
    if (first >= 128)
    {
        uint length = first < 0xe0 ? 2 : first < 0xf0 ? 3 : 4;
        scalar = first & (length == 2 ? 31 : length == 3 ? 15 : 7);
        for (uint i = 1; i < length; i++) scalar = (scalar << 6) | ((uint)value[offset++] & 63);
    }
    if (unicode::whitespace(scalar)) return WordClass.SPACE;
    return scalar == '_' || unicode::alphanumeric(scalar) ? WordClass.IDENTIFIER : WordClass.SYMBOL;
}
fn uint? word_previous(String value, uint offset) @private
{
    grapheme::Boundaries stops = grapheme::boundaries(value)!;
    if (!stops.contains(offset)) return INVALID_SELECTION~;
    uint index;
    while (index < stops.count && stops.offsets[index] < offset) index++;
    while (index && word_class(value, stops.offsets[index - 1]) == WordClass.SPACE) index--;
    if (!index) return 0;
    WordClass kind = word_class(value, stops.offsets[index - 1]);
    while (index && word_class(value, stops.offsets[index - 1]) == kind) index--;
    return stops.offsets[index];
}
fn uint? word_next(String value, uint offset) @private
{
    grapheme::Boundaries stops = grapheme::boundaries(value)!;
    if (!stops.contains(offset)) return INVALID_SELECTION~;
    uint index;
    while (index < stops.count && stops.offsets[index] < offset) index++;
    uint end = stops.count - 1;
    if (index == end) return offset;
    WordClass kind = word_class(value, stops.offsets[index]);
    while (index < end && word_class(value, stops.offsets[index]) == kind) index++;
    while (index < end && word_class(value, stops.offsets[index]) == WordClass.SPACE) index++;
    return stops.offsets[index];
}
