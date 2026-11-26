// Missing-grapheme reporting adapts GPUI text_system.rs:64-228,313-331,
// f0d896f2c18a543335eb155f729d36b624695591, Zed Industries, Apache-2.0.
// Bounded copied values and checked exclusive main-thread owners are C3 policy.
module text;
import text::unicode, ownership;
const MISSING_GLYPH_BYTES=256;
const MISSING_GLYPH_LIMIT=1024;
enum FallbackFontClass : uint { PROPORTIONAL, MONOSPACE }
struct MissingGlyph { char[MISSING_GLYPH_BYTES] bytes; uint length; FallbackFontClass font_class; }
enum MissingGlyphPollState : uint { PENDING, READY, CLOSED }
struct MissingGlyphPoll { MissingGlyphPollState state; uint count; }
struct MissingGlyphReceiver { TextSystem* system; ulong identity,lease; }
struct MissingGlyphSink @private { TextSystem* system; ulong identity; }
excuse { MISSING_GLYPH_GENERATION_EXHAUSTED }
fn bool valid_missing_glyph(MissingGlyph value) @private
    => value.length<=MISSING_GLYPH_BYTES && (value.font_class==FallbackFontClass.PROPORTIONAL || value.font_class==FallbackFontClass.MONOSPACE) && unicode::valid_utf8((String)value.bytes[:value.length]);
fn MissingGlyph? missing_glyph(String grapheme,FallbackFontClass font_class=FallbackFontClass.PROPORTIONAL)
{
    if (grapheme.len>MISSING_GLYPH_BYTES || !unicode::valid_utf8(grapheme) || (font_class!=FallbackFontClass.PROPORTIONAL && font_class!=FallbackFontClass.MONOSPACE)) return INVALID_TEXT~;
    MissingGlyph result={.length=(uint)grapheme.len,.font_class=font_class};
    foreach (i,byte : grapheme) result.bytes[i]=byte;
    return result;
}
fn String? MissingGlyph.grapheme(&self)
{ if (!valid_missing_glyph(*self)) return INVALID_TEXT~; return (String)self.bytes[:self.length]; }
fn uint? MissingGlyph.copy_grapheme(self,char[] output)
{
    if (!valid_missing_glyph(self)) return INVALID_TEXT~;
    if (output.len<self.length) return TEXT_FULL~;
    foreach (i,byte : self.bytes[:self.length]) output[i]=byte;
    return self.length;
}
fn bool same_missing_glyph(MissingGlyph a,MissingGlyph b) @private
    => a.font_class==b.font_class && a.length==b.length && (String)a.bytes[:a.length]==(String)b.bytes[:b.length];
fn bool? MissingGlyph.equals(self,MissingGlyph other)
{ if (!valid_missing_glyph(self) || !valid_missing_glyph(other)) return INVALID_TEXT~; return same_missing_glyph(self,other); }
