// Original bounded C3 views over retained physical shaping. Selected GPUI
// ShapedRun/ShapedGlyph contracts: Zed Industries, Apache-2.0.
module text;
const SHAPED_FONT_LIMIT=64;
const SHAPED_RUN_LIMIT=256;
const SHAPED_GLYPH_LIMIT=8192;
struct ShapedGlyphId { uint value; }
struct GlyphPosition { float x,y; }
struct ShapedGlyph { ShapedGlyphId id; GlyphPosition position; uint index; bool is_emoji; }
struct ShapedCounts { uint fonts,runs,glyphs; }
struct ShapedFontId { WeakTextLine line; uint index; }
struct ShapedRun { ShapedFontId font; uint first,count; float font_size; bool rtl,color_font; }
struct LineFontInfo { FontMetrics metrics; uint glyph_count,weight; Slant slant; Stretch stretch; bool color_font; }
excuse { STALE_SHAPED_FONT }
