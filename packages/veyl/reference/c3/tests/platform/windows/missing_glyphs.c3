module native_missing_glyph_checks;
import text @public, platform::windows::dwrite @public, fallback_checks, missing_glyph_checks, std::io;
alias checks=module fallback_checks;
alias dw=module platform::windows::dwrite;
fn void run()
{
    uint baseline=dw::live_objects;
    text::TextSystem system; system.init()!!; text::MissingGlyphReceiver receiver;
    (void)system.take_missing_glyph_receiver(&receiver)!!; system.enable_missing_glyph_reporting()!!;
    text::FontId font=system.resolve_font(text::font("Segoe UI")!!)!!;
    text::TextLine line=system.layout_line("A𠀀",15.5f,font)!!;
    text::MissingGlyph[2] output; text::MissingGlyphPoll empty=receiver.poll(output[..])!!;
    checks::check(empty.state==text::MissingGlyphPollState.PENDING && !empty.count,"Pinned Windows no-op sink hook does not claim native missing-grapheme detection");
    // Explicit private injection exercises the channel without pretending that
    // DirectWrite detected these values. It never runs an application callback.
    text::MissingGlyph[1] report={text::missing_glyph("👨‍👩‍👧",text::FallbackFontClass.MONOSPACE)!!};
    missing_glyph_checks::sink(&system).report(report[..])!!;
    checks::check(receiver.poll(output[..])!!.count==1 && output[0].equals(report[0])!!,"Native service receives copied injected values through the checked private channel");
    line.release()!!; receiver.release()!!; system.disable_missing_glyph_reporting()!!; system.close()!!;
    checks::check(dw::live_objects==baseline,"Windows enable/disable reporting adds no native resources and source objects balance");
    io::printn("Missing-grapheme V195 Windows CPU passed: source no-op sink lifecycle, ordinary shaping, explicit channel injection and native balance; no detection/App callback claim");
}
