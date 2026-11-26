module text::backend;
import text @public;
uint prewarm_calls,prewarm_count;
text::Font[text::FONT_SERVICE_LIMIT] prewarm_fonts_seen;
fn void prewarm_fonts(FaceData*[] faces)
{
    prewarm_calls++; prewarm_count=(uint)faces.len;
    // Copy weak-only selectors during the call; never retain borrowed faces.
    foreach (i,face : faces)
    { FakeFace* native=face.state; prewarm_fonts_seen[i]=native.font; }
}

module prewarm_font_probe_checks;
import text @public, text::backend @public, fallback_checks, font_fixture, ownership, std::io;
alias checks=module fallback_checks;
alias backend=module text::backend;
fn void run() @noinline
{
    text::TextSystem system; system.init()!!;
    text::Font first=text::font("GPUI-C3-MetricsProbe")!!;
    text::Font second=text::font("GPUI-C3-WrapProbe")!!;
    text::Font[1] stack={first}; system.set_primary_fallbacks(stack[..])!!;
    text::Font[5] fonts={first,text::font("Missing-Prewarm-A")!!,second,text::font("Missing-Prewarm-B")!!,first};
    uint calls=backend::prewarm_calls; uint faces=backend::face_opened;
    uint layouts=backend::face_layout_opened; uint glyphs=backend::face_index_calls;
    ulong epoch=system.epoch;
    system.prewarm_fonts(fonts[..])!!;
    text::FontId a=system.resolve_font(first)!!; text::FontId b=system.resolve_font(second)!!;
    checks::check(backend::prewarm_calls==calls+1 && backend::prewarm_count==2 && text::same_font(backend::prewarm_fonts_seen[0],system.get_font_for_id(a)!!) && text::same_font(backend::prewarm_fonts_seen[1],system.get_font_for_id(b)!!),"Prewarm resolves all descriptors and borrows deduplicated checked faces in first-seen FontId order");
    checks::check(backend::face_opened==faces+2 && backend::face_layout_opened==layouts && backend::face_index_calls==glyphs && system.epoch==epoch,"Prewarm admits primary faces through ordinary resolution without shaping/glyph lookups or epoch mutation");
    uint attempts=backend::face_open_attempts; system.prewarm_fonts(fonts[..])!!;
    checks::check(backend::face_open_attempts==attempts && backend::prewarm_count==2,"Repeated prewarm reuses direct, missing and primary-fallback cache entries");
    text::Font[80] duplicates; foreach (&entry : duplicates) *entry=first;
    system.prewarm_fonts(duplicates[..])!!;
    checks::check(backend::prewarm_count==1,"More input descriptors than service slots succeed when resolved IDs deduplicate");
    system.prewarm_fonts({})!!;
    checks::check(!backend::prewarm_count,"Empty prewarm still invokes the platform hook with an empty slice");
    system.clear()!!; calls=backend::prewarm_calls;
    text::Font invalid=first; invalid.weight=1001; text::Font[2] partial={first,invalid};
    checks::check(checks::@fault_is(system.prewarm_fonts(partial[..]),text::INVALID_TEXT) && system.state.count==1 && backend::prewarm_calls==calls,"Later invalid descriptor preserves prior resolved faces and skips the platform hook");
    system.clear()!!; backend::face_fail_open=true;
    checks::check(checks::@fault_is(system.prewarm_fonts(fonts[..]),text::TEXT_FAILED) && !system.state.count && backend::prewarm_calls==calls,"Native resolution failure skips the hook without falling through to primary fallback"); backend::face_fail_open=false;
    system.set_primary_fallbacks({})!!;
    text::Font[1] missing={text::font("Missing-Prewarm-A")!!};
    checks::check(checks::@fault_is(system.prewarm_fonts(missing[..]),text::FONT_NOT_FOUND) && backend::prewarm_calls==calls,"Confirmed all-missing fonts return the checked resolution fault without invoking the hook");
    system.clear()!!;
    text::Font[65] capacity; foreach (i,&entry : capacity) *entry=text::font("GPUI-C3-MetricsProbe",(uint)i+1)!!;
    checks::check(checks::@fault_is(system.prewarm_fonts(capacity[..]),text::TEXT_FULL) && system.state.count==64 && backend::prewarm_calls==calls,"Unique-font capacity preserves earlier sequential resolution and skips the hook");
    system.clear()!!;
    text::FontRegistry registry; registry.init()!!;
    text::FontFile file=text::font_bytes(&registry,font_fixture::NARROW[..])!!;
    text::FontFile[1] files={file}; text::FontSet provider=text::font_set(&registry,files[..])!!;
    system.set_font_collection(provider)!!;
    String[1] names={"GPUI-C3-TestFont"}; text::FontFallbacks policy=system.font_fallbacks(&registry,names[..])!!;
    text::WeakFontFallbacks weak_policy=policy.downgrade()!!; text::WeakFontFile weak_file=file.downgrade()!!;
    text::Font explicit_font=file.select("GPUI-C3-TestFont")!!.with_fallbacks(policy)!!;
    text::Font[2] selected={text::font("GPUI-C3-TestFont")!!,explicit_font}; system.prewarm_fonts(selected[..])!!;
    checks::check(backend::prewarm_count==2 && text::set_sourced(backend::prewarm_fonts_seen[0]) && text::same_font(backend::prewarm_fonts_seen[1],explicit_font),"Prewarm preserves provider-first resolution and explicit source/fallback policy identity");
    policy.release()!!; provider.release()!!; file.release()!!;
    checks::check(checks::@fault_is(registry.close(),ownership::OWNERS_REMAIN),"Prewarmed resolution retains ordinary source and policy pins");
    system.clear()!!;
    checks::check(checks::@fault_is(weak_policy.upgrade(),ownership::STALE_HANDLE) && system.has_font_collection()!!,"Clear expires face policy pins while preserving configured provider");
    system.prewarm_fonts(selected[:1])!!; system.close()!!;
    checks::check(checks::@fault_is(weak_file.upgrade(),ownership::STALE_HANDLE),"Service close retires all prewarmed source/provider pins"); registry.close()!!;
    io::printn("Synthetic prewarm passed: ordered resolved-ID dedup/cache reuse, no shaping, sequential failure/capacity, provider/source/policy pins and clear/close");
}
