module native_prewarm_font_checks;
import text @public, text::backend @public, platform::windows::dwrite @public, fallback_checks, font_fixture, ownership, std::io;
alias dw=module platform::windows::dwrite;
alias checks=module fallback_checks;
fn void run() @noinline
{
    uint baseline=dw::live_objects;
    text::FontRegistry registry; registry.init()!!;
    text::TextSystem system; system.init()!!;
    text::FontFile file=text::font_bytes(&registry,font_fixture::METRICS[..])!!;
    text::FontFile[1] files={file}; text::FontSet provider=text::font_set(&registry,files[..])!!;
    system.set_font_collection(provider)!!;
    text::Font explicit_font=file.select("GPUI-C3-MetricFont")!!;
    text::Font[1] stack={explicit_font}; system.set_primary_fallbacks(stack[..])!!;
    text::Font requested=text::font("GPUI-C3-MetricFont")!!;
    text::Font installed=text::font("Segoe UI")!!;
    text::Font[5] fonts={requested,explicit_font,text::font("Missing-Prewarm-Source-Probe")!!,installed,requested};
    ulong epoch=system.epoch; system.prewarm_fonts(fonts[..])!!;
    checks::check(system.state.count==3 && system.epoch==epoch,"Native prewarm resolves provider, explicit bundled and installed sources without changing font epoch");
    text::FontId provider_id=system.resolve_font(requested)!!;
    text::FontId file_id=system.resolve_font(explicit_font)!!;
    checks::check(text::set_sourced(system.get_font_for_id(provider_id)!!) && text::same_font(system.get_font_for_id(file_id)!!,explicit_font) && system.resolve_font(fonts[2])!!.equals(file_id),"Native prewarm preserves provider-first, explicit-source and ordered primary fallback semantics");
    uint objects=dw::live_objects; system.prewarm_fonts(fonts[..])!!;
    system.prewarm_fonts({})!!;
    text::backend::FaceData*[2] faces={&text::font_entry(&system,provider_id)!!.face,&text::font_entry(&system,file_id)!!.face}; text::backend::prewarm_fonts(faces[..]);
    checks::check(dw::live_objects==objects && system.state.count==3,"Pinned Windows default hook retains no additional native objects; repeated prewarm reuses resolved faces");
    text::TextLine line=system.layout_line("m0",20,file_id)!!;
    checks::check(line.measurements()!!.width==30,"Ordinary native shaping after prewarm preserves the authored m/zero advance oracle"); line.release()!!;
    provider.release()!!; file.release()!!;
    checks::check(checks::@fault_is(registry.close(),ownership::OWNERS_REMAIN),"Native prewarmed faces and provider retain explicit bundled source ownership");
    system.clear()!!;
    checks::check(checks::@fault_is(system.font_metrics(file_id),text::STALE_FONT_ID),"Clear expires prewarmed IDs");
    system.prewarm_fonts(fonts[:1])!!;
    checks::check(system.has_font_collection()!! && system.resolve_font(requested)!!.epoch==epoch+1,"Native prewarm after clear resolves a fresh ID through the retained provider");
    system.close()!!; registry.close()!!;
    checks::check(dw::live_objects==baseline,"Native prewarm closes every resolved face/source/provider object");
    io::printn("Native prewarm CPU passed: source Windows no-op hook, provider/bundled/installed resolution, cache reuse, normal shaping, clear and balanced native lifetime");
}
