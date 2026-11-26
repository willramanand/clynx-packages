module force_width_probe_checks;
import text @public, text::backend @public, ui, force_width_checks, glyph_snapshot_checks, glyph_raster_probe_checks, std::io;
alias checks=module glyph_snapshot_checks;
alias backend=module text::backend;
fn void distinct_packets(text::TextLine line)
{
    (void)line.shaped_counts()!!;
    backend::RichProbe* probe=text::line_resource(line)!!.layout.state;
    // The fake adapter uses identical mask bytes for A/B. Distinct actual-em
    // run options keep the second shelf reservation meaningful after exact
    // copied-content reuse, without mutating any published packet.
    for (uint i=0;i<probe.shape_counts.runs;i++) if (i%2) probe.shape_runs[i].font_size=21;
}
fn void depth(ui::Scene* scene,text::TextLine line,uint remaining) @noinline
{
    if (remaining) { depth(scene,line,remaining-1); return; }
    ui::GlyphInstance[4] instances;
    checks::check(scene.prepare_line_glyphs(line,instances[..],10,10)!!.instances==4,"Default-stack depth16 line preparation uses heap staging");
    scene.glyph_line(instances[..],{1,1,1,1})!!;
}
fn void run() @noinline
{
    glyph_raster_probe_checks::reset();
    text::TextSystem system; system.init()!!; text::FontId id=system.font_id(text::font("GPUI-C3-WrapProbe")!!)!!;
    text::TextLine plain=system.layout_line("ABAB",20,id)!!; force_width_checks::disabled(plain); plain.release()!!;
    force_width_checks::cache(&system,id);
    text::TextLine line=system.layout_line("ABAB",20,id,{},text::line_force_width(8)!!)!!; force_width_checks::geometry(line); distinct_packets(line);
    ui::Scene* scene=mem::new(ui::Scene); defer mem::free(scene); scene.reset_text()!!;
    ui::GlyphInstance[5] instances; instances[0].placement.device_x=777; instances[4].placement.device_x=991;
    uint calls=backend::raster_calls; ulong identity=text::next_glyph_snapshot_identity;
    checks::check(checks::@fault_is(scene.prepare_line_glyphs(line,instances[:3],10,10),text::TEXT_FULL) && backend::raster_calls==calls && !text::line_resource(line)!!.rasters && instances[0].placement.device_x==777,"Short caller instance capacity rejects before native raster/cache/atlas publication");
    // Synthetic packet fails after extraction; no line raster cache/IDs publish.
    backend::raster_bad=1;
    checks::check(checks::@fault_is(scene.prepare_line_glyphs(line,instances[..],10,10),text::TEXT_FAILED) && !text::line_resource(line)!!.rasters && !scene.atlas.glyphs.count && text::next_glyph_snapshot_identity==identity && instances[0].placement.device_x==777,"Malformed successful packet cannot publish any batch state"); backend::raster_bad=0;
    scene.atlas.x=text::WIDTH-6; scene.atlas.y=text::HEIGHT-8;
    checks::check(checks::@fault_is(scene.prepare_line_glyphs(line,instances[..],10,10),text::TEXT_FULL) && !text::line_resource(line)!!.rasters && !scene.atlas.glyphs.count && text::next_glyph_snapshot_identity==identity && scene.atlas.x==text::WIDTH-6 && instances[0].placement.device_x==777,"Late second unique raster shelf failure rolls back line cache, IDs, Atlas and caller instances");
    scene.atlas.reset()!!;
    text::next_glyph_snapshot_identity=ulong::max-1;
    checks::check(checks::@fault_is(scene.prepare_line_glyphs(line,instances[..],10,10),text::GLYPH_IDENTITY_EXHAUSTED) && !text::line_resource(line)!!.rasters && !scene.atlas.glyphs.count && text::next_glyph_snapshot_identity==ulong::max-1,"Late second resource identity reservation failure publishes no earlier cache/ID changes");
    text::next_glyph_snapshot_identity=identity;
    ui::GlyphLineInfo info=scene.prepare_line_glyphs(line,instances[..],10,10)!!;
    checks::check(info.instances==4 && info.measurements.width==48 && instances[4].placement.device_x==991 && instances[1].placement.device_x==18 && scene.atlas.glyphs.count==2 && text::line_resource(line)!!.rasters.count==2,"Successful batch shares repeated exact font/glyph/raster keys and preserves caller tail");
    calls=backend::raster_calls; uint x=scene.atlas.x;
    (void)scene.prepare_line_glyphs(line,instances[..],20,10)!!;
    checks::check(backend::raster_calls==calls && scene.atlas.x==x && instances[1].placement.device_x==28,"Integer relocation reuses stable line packet IDs and existing atlas tiles");
    // A late phase miss that cannot fit must preserve existing cache entries.
    scene.atlas.x=text::WIDTH; scene.atlas.y=text::HEIGHT; scene.atlas.shelf_height=0;
    identity=text::next_glyph_snapshot_identity;
    checks::check(checks::@fault_is(scene.prepare_line_glyphs(line,instances[..],20.25f,10),text::TEXT_FULL) && text::line_resource(line)!!.rasters.count==2 && scene.atlas.glyphs.count==2 && text::next_glyph_snapshot_identity==identity && instances[0].placement.device_x==20,"Late miss after earlier cache hits publishes no partial new line rasters or instances");
    scene.count=scene.quads.len-3; scene.quads[scene.count].x=777;
    checks::check(checks::@fault_is(scene.glyph_line(instances[:4],{1,1,1,1}),ui::SCENE_FULL) && scene.count==scene.quads.len-3 && scene.quads[scene.count].x==777,"Last glyph Scene capacity failure publishes no earlier quads");
    scene.reset(); scene.atlas.reset()!!; depth(scene,line,16);
    (void)scene.prepare_line_glyphs(line,instances[..],20,10)!!;
    ui::GlyphInstance last=instances[3]; instances[3].sprite.atlas++; scene.reset(); scene.quads[0].x=777;
    checks::check(checks::@fault_is(scene.glyph_line(instances[:4],{1,1,1,1}),text::STALE_GLYPH_SPRITE) && !scene.count && scene.quads[0].x==777,"Late foreign instance validates before publishing earlier glyph quads"); instances[3]=last;
    line.release()!!;
    // Successful cold variants replace retained masks within the same bound.
    text::TextLine single=system.layout_line("A",20,system.font_id(text::font("GPUI-C3-MetricsProbe")!!)!!)!!; scene.atlas.reset()!!;
    for (uint palette=0;palette<64;palette++) (void)scene.prepare_line_glyphs(single,instances[..],10,10,1,text::GlyphRasterMode.OUTLINE,palette)!!;
    calls=backend::raster_calls; identity=text::next_glyph_snapshot_identity;
    (void)scene.prepare_line_glyphs(single,instances[..],10,10,1,text::GlyphRasterMode.OUTLINE,64)!!;
    checks::check(text::line_resource(single)!!.rasters.count==64 && backend::raster_calls==calls+1 && text::next_glyph_snapshot_identity==identity+1,"Cold65th variant commits a replacement while retaining exactly64 owned raster packets");
    single.release()!!;
    // Recover original independent instances before closing the source system.
    line=system.layout_line("ABAB",20,id,{},text::line_force_width(8)!!)!!; distinct_packets(line); scene.atlas.reset()!!;
    (void)scene.prepare_line_glyphs(line,instances[..],20,10)!!; line.release()!!; system.close()!!; scene.reset(); scene.glyph_line(instances[:4],{0.1f,0.2f,0.3f,0.4f})!!;
    checks::check(scene.count==4 && scene.quads[0].a==0.4f,"Copied line instances remain paintable after source line, raster cache and system close");
    scene.atlas.reset()!!;
    checks::check(checks::@fault_is(scene.glyph_line(instances[:4],{1,1,1,1}),text::STALE_GLYPH_SPRITE),"Reset expires copied batch instances");
    io::printn("Force-width V185 fake geometry/cache/bulk atomicity checks passed");
}
