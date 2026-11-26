module glyph_image_checks;
import text @public, ownership, std::io, libc;
fn void check(bool value,String message)
{
    if (!value) { io::eprintfn("GLYPH IMAGE V176 CHECK FAILED: %s",message); libc::exit(1); }
}
macro bool @fault_is(#expression,fault expected)
{
    if (catch err=#expression) return err==expected;
    return false;
}
// Called against both real and synthetic retained physical-face views.
fn void guarded_queries(text::TextLine line,text::ShapedFontId font,uint glyph_count)
{
    check(@fault_is(line.shaped_glyph_image_info(font,{0},0),text::INVALID_TEXT) &&
        @fault_is(line.shaped_glyph_image_info(font,{0},1000001),text::INVALID_TEXT),"Zero and excessive ppem reject before image query");
    check(@fault_is(line.shaped_glyph_image_info(font,{glyph_count},14),text::INVALID_GLYPH_ID),"Out-of-range physical glyph rejects before image query");
    text::ShapedFontId invalid=font; invalid.index=64;
    check(@fault_is(line.shaped_glyph_image_info(invalid,{0},14),text::STALE_SHAPED_FONT),"Out-of-range line-scoped font view rejects before image query");
}
fn void run()
{
    text::TextLine stale; text::ShapedFontId font;
    check(@fault_is(stale.shaped_glyph_image_info(font,{0}),ownership::STALE_HANDLE) &&
        @fault_is(stale.shaped_glyph_image_info(font,{uint::max},0),ownership::STALE_HANDLE),
        "Stale line lifetime check precedes image metadata, malformed glyph or ppem admission");
    io::printn("Glyph image V176 public guard checks passed");
}
