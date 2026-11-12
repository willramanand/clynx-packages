// Isolated-character wrapping adapts pinned GPUI text_system/line_wrapper.rs
// f0d896f2c18a543335eb155f729d36b624695591, Zed Industries, Apache-2.0.
// Explicit bounded C3 ownership/cache storage is original; see third-party notices.
module text;
import text::unicode, text::grapheme, input, ownership, std::math;
const LINE_WRAPPER_LIMIT=16;
const LINE_WRAPPER_POOL_LIMIT=8;
const LINE_WRAPPER_OTHER_LIMIT=64;
const LINE_WRAPPER_MAX_INDENT=256;
enum IndentMode : uint { SAME_INDENT, NO_INDENT, EXTRA_COLUMNS }
struct IndentAdjustment { IndentMode mode; uint extra; }
enum LineFragmentKind : uint { TEXT, ELEMENT }
struct LineFragment { LineFragmentKind kind; String text; float width; uint len_utf8; }
struct WrapperBoundary { uint ix,next_indent; }
struct WrapperBoundaries { WrapperBoundary[MAX_TEXT] entries; uint count; }
struct WrapperText { char[MAX_TEXT] bytes; uint length; TruncationPlan plan; }
struct WrapperTruncated { WrapperText text; TextRuns styles; bool changed; }
fn String? WrapperText.value(&self)
{
    if (self.length>MAX_TEXT || !unicode::valid_utf8((String)self.bytes[:self.length])) return INVALID_TEXT~;
    return (String)self.bytes[:self.length];
}
struct WrapperTruncateIndex { uint ix; bool found; }
fn LineFragment line_fragment(String value) => {.kind=LineFragmentKind.TEXT,.text=value};
fn LineFragment line_element(float width,uint len_utf8) => {.kind=LineFragmentKind.ELEMENT,.width=width,.len_utf8=len_utf8};
struct WrapperScalarWidth @private { uint scalar; float width; }
struct WrapperWidths @private
{
    float[128] ascii; bool[128] ascii_set;
    WrapperScalarWidth[LINE_WRAPPER_OTHER_LIMIT] other; uint count,next;
}
struct WrapperData @private { FontId font; float size; WrapperWidths widths; }
struct WrapperSlot @private { WrapperData* data; ulong generation; }
struct WrapperIdle @private { WrapperData* data; }
struct LineWrapperPool @private
{
    WrapperSlot[LINE_WRAPPER_LIMIT] slots;
    WrapperIdle[LINE_WRAPPER_POOL_LIMIT] idle; uint idle_count,idle_next;
}
// Exclusive mutable handle: assignment aliases this lease; release expires aliases.
// No clone/weak API: an independent wrapper is obtained from TextSystem.line_wrapper.
struct LineWrapperHandle { TextSystem* system; ulong identity,generation; uint slot; }
fn void? wrapper_width_valid(float width) @private
{ if (!math::is_finite(width) || width<0 || width>1000000) return INVALID_TEXT~; }

