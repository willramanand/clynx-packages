// Copied retained styled glyph packets; no implicit source retention. Selected
// GPUI line.rs paint concepts: Zed Industries, Apache-2.0.
module ui;
import text;
enum GlyphLinePaintPass : uint { BACKGROUND, FOREGROUND, BOTH }
struct GlyphAlignWidth { float width; bool enabled; }
struct StyledGlyphInstance { GlyphInstance instance; Color foreground; }
enum StyledGlyphOpKind : uint { GLYPH, BACKGROUND, UNDERLINE, STRIKETHROUGH }
const STYLED_GLYPH_OP_LIMIT=text::SHAPED_GLYPH_LIMIT+3*text::FONT_RUN_LIMIT;
// Bounds and decoration thickness are device pixels. Underline/strike bounds
// describe the unsnapped device span; execution applies existing stroke snapping.
// BACKGROUND bounds already have source edge snapping/clamping applied. GLYPH
// uses only glyph; start/end are original UTF8 bytes for decorations.
struct StyledGlyphOp
{
    StyledGlyphOpKind kind; uint glyph; Rect bounds; Color color;
    text::Decoration decoration; uint start,end;
}
struct StyledGlyphLineInfo
{
    text::LineMeasurements measurements; // Original logical layout values.
    Rect bounds; // Covered device source-layer bounds (floor near / ceil far).
    uint instances,operations;
}
