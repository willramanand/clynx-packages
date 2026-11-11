// Actual CPU DirectWrite retention and late extraction/admission cleanup.
module native_glyph_snapshot_checks;
import text @public, text::backend @public, platform::windows::dwrite @public, ui, font_fixture, ownership, glyph_snapshot_checks, std::io;
alias dw=module platform::windows::dwrite;
alias checks=module glyph_snapshot_checks;
dw::Alpha original_alpha;
uint alpha_calls;
fn int fail_alpha(dw::Object* analysis,uint kind,dw::Rect* bounds,char* output,uint length)
{
    int status=original_alpha(analysis,kind,bounds,output,length);
    alpha_calls++;
    return alpha_calls==2 ? -2147467259 : status;
}
fn void depth(text::TextLine line,text::GlyphRasterRegistry* registry,text::ShapedFontId font,uint remaining) @noinline
{
    if (remaining) { depth(line,registry,font,remaining-1); return; }
    text::GlyphRasterSnapshot snapshot=line.snapshot_shaped_glyph(registry,font,{2},text::glyph_raster_options(20))!!;
    checks::check(snapshot.info()!!.layers==1,"Native snapshot capture at default-stack depth16 uses heap staging"); snapshot.release()!!;
}
fn void run() @noinline
{
    uint baseline=dw::live_objects;
    text::FontRegistry fonts; fonts.init()!!;
    text::FontFile file=text::font_bytes(&fonts,font_fixture::COLOR[..])!!;
    text::TextSystem system; system.init()!!;
    text::TextLine line=system.layout_line("A",20,system.font_id(file.select("GPUI-C3-ColorFont")!!)!!)!!;
    text::ShapedRun[1] runs; (void)line.copy_shaped_runs(0,runs[..])!!;
    text::GlyphRasterRegistry registry; registry.init()!!;
    text::GlyphRasterOptions options=text::glyph_raster_options(17.25f,1.5f); options.phase.x=2; options.mode=text::GlyphRasterMode.PREFER_COLR; options.palette=1;
    uint live=dw::live_objects; ulong identity=text::next_glyph_snapshot_identity;
    original_alpha=dw::glyph_raster_api.alpha; dw::glyph_raster_api.alpha=&fail_alpha; alpha_calls=0;
    checks::check(checks::@fault_is(line.snapshot_shaped_glyph(&registry,runs[0].font,{2},options),text::TEXT_FAILED) && alpha_calls==2 && dw::live_objects==live && text::next_glyph_snapshot_identity==identity,"Second native alpha failure closes staged analyses/masks and publishes no snapshot identity");
    dw::glyph_raster_api.alpha=original_alpha;
    text::GlyphRasterSnapshot[64] owners;
    foreach (&owner : owners) *owner=checks::tiny(&registry);
    live=dw::live_objects; identity=text::next_glyph_snapshot_identity;
    checks::check(checks::@fault_is(line.snapshot_shaped_glyph(&registry,runs[0].font,{2},options),ownership::CAPACITY) && dw::live_objects==live && text::next_glyph_snapshot_identity==identity,"Native success followed by full owner registry retires packet/native temporaries without publishing");
    foreach (&owner : owners) owner.release()!!;
    depth(line,&registry,runs[0].font,16);
    text::GlyphRasterSnapshot snapshot=line.snapshot_shaped_glyph(&registry,runs[0].font,{2},options)!!;
    checks::check(snapshot.info()!!.layers==3 && snapshot.options()!!.phase.x==2 && snapshot.options()!!.palette==1,"Snapshot stores exact actual-face COLR options and copied ordered layers");
    ui::Scene* scene=mem::new(ui::Scene); defer mem::free(scene); scene.reset_text()!!;
    text::GlyphSprite sprite=scene.atlas.prepare_glyph(snapshot)!!;
    snapshot.release()!!; registry.close()!!;
    line.release()!!; system.close()!!; file.release()!!; fonts.close()!!;
    checks::check(dw::live_objects==baseline,"No atlas entry retains a physical face, source, layout, analysis or factory");
    scene.glyph_sprite(sprite,{20,30,{2,0},1.5f},{0.1f,0.2f,0.3f,0.4f})!!;
    checks::check(scene.count==3 && scene.quads[2].r==0.1f && scene.quads[2].a==0.4f,"Native source registry and font closure leave admitted glyph pixels/layers paintable");
    io::printn("Native glyph snapshot V182 staged cleanup and source-independent sprite checks passed");
}
