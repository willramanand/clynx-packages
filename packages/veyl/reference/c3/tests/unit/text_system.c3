module text_system_checks;
import text, fallback_checks, ownership, std::io;
alias checks=module fallback_checks;
fn void values()
{
    text::TextLine unissued; text::WeakTextLine absent;
    checks::check(checks::@fault_is(unissued.measurements(),ownership::STALE_HANDLE) && checks::@fault_is(absent.upgrade(),ownership::STALE_HANDLE),"Unissued retained line owner/weak values reject before service access");
    text::WrappedLine no_wrapper; text::WeakWrappedLine no_wrapped_weak;
    checks::check(checks::@fault_is(no_wrapper.size(),ownership::STALE_HANDLE) && checks::@fault_is(no_wrapped_weak.upgrade(),ownership::STALE_HANDLE),"Unissued wrapped line owner and weak value reject before parent access");
    text::FontSet no_set; text::WeakFontSet no_set_weak;
    checks::check(checks::@fault_is(no_set.family_count(),ownership::STALE_HANDLE) && checks::@fault_is(no_set_weak.upgrade(),ownership::STALE_HANDLE),"Unissued font-set owners and selectors reject before registry access");
    checks::check(checks::@fault_is(text::line_wrap(-1),text::INVALID_TEXT) && checks::@fault_is(text::line_wrap(1,65),text::INVALID_TEXT),"Wrapped line options reject invalid width and clamp bounds");
    checks::check(text::font_name_with_fallbacks(".SystemUIFont","Custom UI")=="Custom UI" && text::font_name_with_fallbacks(".SystemUIFont","")=="","System UI alias borrows the supplied platform family without owner or availability claim");
    checks::check(text::font_name_with_fallbacks(".ZedSans","")=="IBM Plex Sans" && text::font_name_with_fallbacks("Zed Plex Sans","")=="IBM Plex Sans","Current and legacy sans aliases preserve exact pinned mapping");
    checks::check(text::font_name_with_fallbacks(".ZedMono","")=="Lilex" && text::font_name_with_fallbacks("Zed Plex Mono","")=="Lilex","Current and legacy mono aliases preserve exact pinned mapping");
    checks::check(text::font_name_with_fallbacks(".zedsans","Other")==".zedsans" && text::font_name_with_fallbacks("Original Family","Other")=="Original Family","Unrecognized and differently cased names pass through exactly");
    text::TextSystem system;
    text::FontId none; text::GlyphId glyph;
    checks::check(checks::@fault_is(system.font_metrics(none),text::TEXT_SYSTEM_CLOSED),"Uninitialized text service rejects before state access");
    system.init()!!;
    checks::check(checks::@fault_is(system.font_metrics(none),text::STALE_FONT_ID) && checks::@fault_is(system.glyph_metrics(glyph,20),text::STALE_FONT_ID),"Unissued typed font/glyph values never index service storage");
    system.close()!!;
    checks::check(checks::@fault_is(system.font_metrics(none),text::TEXT_SYSTEM_CLOSED),"Closed text service retains guarded tombstone");
    io::printn("Text service V157 values passed: unissued typed IDs and explicit initialized/closed guards");
}
