module text_system_checks;
import text, fallback_checks, std::io;
alias checks=module fallback_checks;
fn void values()
{
    text::TextSystem system;
    text::FontId none; text::GlyphId glyph;
    checks::check(checks::@fault_is(system.font_metrics(none),text::TEXT_SYSTEM_CLOSED),"Uninitialized text service rejects before state access");
    system.init()!!;
    checks::check(checks::@fault_is(system.font_metrics(none),text::STALE_FONT_ID) && checks::@fault_is(system.glyph_metrics(glyph,20),text::STALE_FONT_ID),"Unissued typed font/glyph values never index service storage");
    system.close()!!;
    checks::check(checks::@fault_is(system.font_metrics(none),text::TEXT_SYSTEM_CLOSED),"Closed text service retains guarded tombstone");
    io::printn("Text service V157 values passed: unissued typed IDs and explicit initialized/closed guards");
}
