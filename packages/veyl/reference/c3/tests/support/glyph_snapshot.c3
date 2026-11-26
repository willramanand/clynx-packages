module glyph_snapshot_probe_checks;
import text @public, text::backend @public, glyph_snapshot_checks, glyph_raster_probe_checks, ownership, std::io;
alias checks=module glyph_snapshot_checks;
alias backend=module text::backend;
fn void run()
{
    glyph_raster_probe_checks::reset();
    text::TextSystem system; system.init()!!;
    text::TextLine line=system.layout_line("m",20,system.font_id(text::font("GPUI-C3-MetricsProbe")!!)!!)!!;
    text::ShapedRun[1] runs; (void)line.copy_shaped_runs(0,runs[..])!!;
    text::GlyphRasterRegistry registry; registry.init()!!;
    uint fills=backend::raster_fills; uint opens=backend::retained_open_calls; uint configured=backend::retained_configure_calls;
    text::GlyphRasterOptions options=text::glyph_raster_options(20); options.mode=text::GlyphRasterMode.PREFER_COLR;
    text::GlyphRasterSnapshot snapshot=line.snapshot_shaped_glyph(&registry,runs[0].font,{5},options)!!;
    checks::check(backend::raster_fills==fills+1 && snapshot.info()!!.layers==3 && backend::retained_open_calls==opens && backend::retained_configure_calls==configured,
        "Snapshot convenience adopts one staged physical raster without reopening or querying twice");
    snapshot.release()!!;
    ulong identity=text::next_glyph_snapshot_identity;
    backend::raster_bad=1;
    checks::check(checks::@fault_is(line.snapshot_shaped_glyph(&registry,runs[0].font,{5},options),text::TEXT_FAILED) && text::next_glyph_snapshot_identity==identity,"Malformed late native packet cannot publish snapshot/identity");
    backend::raster_bad=0; backend::raster_status=backend::GlyphRasterResult.FAILED;
    checks::check(checks::@fault_is(line.snapshot_shaped_glyph(&registry,runs[0].font,{5},options),text::TEXT_FAILED),"Native late failure keeps snapshot registry reusable");
    glyph_raster_probe_checks::reset();
    text::GlyphRasterSnapshot[64] owners;
    foreach (&owner : owners) *owner=checks::tiny(&registry);
    checks::check(checks::@fault_is(line.snapshot_shaped_glyph(&registry,runs[0].font,{5},options),ownership::CAPACITY),"Owner admission after raster staging closes the unpublishable native packet");
    foreach (&owner : owners) owner.release()!!;
    snapshot=line.snapshot_shaped_glyph(&registry,runs[0].font,{5},options)!!;
    line.release()!!; system.close()!!;
    char[47] copied; text::GlyphRasterLayer[3] layers;
    checks::check(snapshot.copy_masks(0,copied[..])!!==47 && copied[0]==17 && snapshot.copy_layers(0,layers[..])!!==3 && layers[2].foreground,"Owned copied packet remains readable after all original text owners close");
    snapshot.release()!!; registry.close()!!;
    io::printn("Glyph snapshot V182 fake capture/publication checks passed");
}
