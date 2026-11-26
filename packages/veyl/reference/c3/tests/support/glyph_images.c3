// Synthetic per-glyph diagnostics only; no bitmap/complex-font qualification.
module text::backend;
import text @public;
uint image_calls,image_last_glyph,image_last_ppem;
GlyphImageResult image_status;
text::GlyphImageInfo image_response;
bool image_bad_missing,image_bad_status,image_size_sensitive;
fn GlyphImageResult Layout.shaped_glyph_image_info(&self,uint font,uint glyph,uint ppem,text::GlyphImageInfo* output)
{
    image_calls++; image_last_glyph=glyph; image_last_ppem=ppem;
    RichProbe* probe=self.state;
    if (!probe || !probe.shape_ready || !output || font>=probe.shape_counts.fonts || glyph>=512 || !ppem || ppem>1000000) return GlyphImageResult.FAILED;
    *output=image_response;
    output.missing=image_bad_missing ? glyph!=0 : glyph==0;
    if (image_size_sensitive) output.advertised.png=ppem==32;
    if (image_bad_status) return bitcast((uint)9,GlyphImageResult);
    return image_status;
}

module glyph_image_probe_checks;
import text @public, text::backend @public, glyph_image_checks, ownership, std::io;
alias checks=module glyph_image_checks;
alias backend=module text::backend;
fn void run()
{
    text::TextSystem system; system.init()!!;
    text::FontId id=system.font_id(text::font("GPUI-C3-MetricsProbe")!!)!!;
    text::TextLine line=system.layout_line("m",20,id)!!;
    text::ShapedRun[1] runs; (void)line.copy_shaped_runs(0,runs[..])!!;
    text::ShapedFontId font=runs[0].font;
    backend::image_status=backend::GlyphImageResult.OK; backend::image_response={};
    backend::image_calls=0;
    checks::guarded_queries(line,font,512);
    checks::check(!backend::image_calls,"Common malformed-input guards run before synthetic native image requests");
    uint opened=backend::retained_open_calls; uint configured=backend::retained_configure_calls; uint captures=backend::shape_capture_calls;
    backend::image_response.color_translation=true;
    text::GlyphImageInfo result=line.shaped_glyph_image_info(font,{5})!!;
    checks::check(!result.advertised.truetype && !result.advertised.colr && result.color_translation && !result.missing &&
        !line.shaped_font(font)!!.color_font && backend::image_last_ppem==14 && backend::image_last_glyph==5,
        "Independent color translation does not follow advertised formats or per-face color metadata");
    backend::image_response={.advertised={true,true,true,true,true,true,true,true,true}};
    result=line.shaped_glyph_image_info(font,{5})!!;
    checks::check(result.advertised.truetype && result.advertised.cff && result.advertised.colr && result.advertised.svg &&
        result.advertised.png && result.advertised.jpeg && result.advertised.tiff && result.advertised.bgra && result.advertised.colr_paint_tree && !result.color_translation,
        "All nine advertised format flags remain distinct from color translation");
    backend::image_response={}; backend::image_size_sensitive=true;
    checks::check(line.shaped_glyph_image_info(font,{5},32)!!.advertised.png && !line.shaped_glyph_image_info(font,{5},31)!!.advertised.png &&
        !line.shaped_glyph_image_info(font,{1},32)!!.missing && line.shaped_glyph_image_info(font,{0},32)!!.missing,
        "Exact ppem reaches size-sensitive metadata and only physical glyph zero means missing");
    (void)line.shaped_glyph_image_info(font,{5},1000000)!!;
    checks::check(backend::image_last_ppem==1000000,"Maximum admitted diagnostic ppem forwards without truncation");
    backend::image_size_sensitive=false;
    backend::image_status=backend::GlyphImageResult.UNAVAILABLE;
    checks::check(checks::@fault_is(line.shaped_glyph_image_info(font,{5}),text::GLYPH_IMAGE_UNAVAILABLE),"Unavailable native interfaces have an explicit public fault");
    backend::image_status=backend::GlyphImageResult.FAILED;
    checks::check(checks::@fault_is(line.shaped_glyph_image_info(font,{5}),text::TEXT_FAILED),"Backend image failure cannot publish partially written diagnostics");
    backend::image_status=backend::GlyphImageResult.OK; backend::image_bad_missing=true;
    checks::check(checks::@fault_is(line.shaped_glyph_image_info(font,{5}),text::TEXT_FAILED) &&
        checks::@fault_is(line.shaped_glyph_image_info(font,{0}),text::TEXT_FAILED),"Malformed missing-glyph status is checked after native success");
    backend::image_bad_missing=false; backend::image_bad_status=true;
    checks::check(checks::@fault_is(line.shaped_glyph_image_info(font,{5}),text::TEXT_FAILED),"Unknown backend result status cannot masquerade as success"); backend::image_bad_status=false;
    text::TextLine clone=line.clone()!!; text::TextLine borrowed=line; borrowed.release()!!;
    uint queried=backend::image_calls;
    checks::check(checks::@fault_is(line.shaped_glyph_image_info(font,{5}),ownership::STALE_HANDLE) && backend::image_calls==queried,
        "Released aliases reject before diagnostic queries while explicit clone keeps physical view alive");
    system.clear()!!;
    checks::check(!clone.shaped_glyph_image_info(font,{5})!!.missing,"Retained physical diagnostics survive font-service clear");
    text::FontId next_id=system.font_id(text::font("GPUI-C3-MetricsProbe")!!)!!;
    text::TextLine another=system.layout_line("m",20,next_id)!!;
    queried=backend::image_calls;
    checks::check(checks::@fault_is(another.shaped_glyph_image_info(font,{5}),text::STALE_SHAPED_FONT) && backend::image_calls==queried,
        "Foreign same-system physical font views reject before native image queries");
    uint thread=system.thread; system.thread++;
    checks::check(checks::@fault_is(clone.shaped_glyph_image_info(font,{5}),text::WRONG_THREAD) && backend::image_calls==queried,
        "Diagnostic thread guard remains ordinary optimized-build code"); system.thread=thread;
    checks::check(backend::retained_open_calls==opened+1 && backend::retained_configure_calls==configured+1 && backend::shape_capture_calls==captures,
        "Diagnostic queries reuse original capture without reopen/configure/Draw or recapturing a foreign line");
    clone.release()!!;
    checks::check(checks::@fault_is(another.shaped_glyph_image_info(font,{5}),text::STALE_SHAPED_FONT) && backend::image_calls==queried,
        "Final physical-line retirement cannot be revived by a different line");
    another.release()!!; system.close()!!;
    backend::image_response={}; backend::image_status=backend::GlyphImageResult.OK;
    io::printn("Glyph image V176 synthetic checks passed: independent formats/color, ppem, missing, retry and checked physical-face lifetime");
}
