// Authored synthetic captured-glyph fixtures. Native/oracle evidence is separate.
module styled_glyph_line_probe_checks;
import text @public, text::backend @public, ui @public, styled_glyph_line_checks, glyph_raster_probe_checks, ownership, std::io;
alias checks=module styled_glyph_line_checks;
alias backend=module text::backend;
fn ui::StyledGlyphLineInfo? prepare(ui::Scene* scene,text::StyledTextLine line,ui::StyledGlyphInstance[] instances,ui::StyledGlyphOp[] operations,float x=10,float y=10,ui::GlyphLinePaintPass pass=ui::GlyphLinePaintPass.BOTH)
{ return scene.prepare_styled_line_glyphs(line,instances,operations,x,y,30,1,text::TextAlignment.START,{},text::GlyphRasterMode.OUTLINE,0,pass); }
fn void cache_and_failures() @noinline
{
    glyph_raster_probe_checks::reset();
    // Different glyph IDs alone no longer force separate tiles: the atlas
    // correctly reuses byte-identical rasters. Author genuinely distinct masks.
    backend::raster_distinct_glyphs=true;defer backend::raster_distinct_glyphs=false;
    text::TextSystem system; system.init()!!; text::WindowTextSystem service; service.init(&system)!!;
    text::Font font=text::font("GPUI-C3-WrapProbe")!!;
    text::TextRun[2] runs={{.length=2,.font=font,.color={1,0,0,0.8f},.background={0.1f,0.2f,0.3f,0.5f},.underline=text::decoration()!!,.has_background=true},
        {.length=2,.font=font,.color={0,1,0,0.6f},.background={0.4f,0.3f,0.2f,0.5f},.strikethrough=text::decoration()!!,.has_background=true}};
    text::StyledTextLine line=service.shape_line("ABAB",20,runs[..])!!;
    text::TextLine original=line.layout()!!; text::TextLineData* data=text::line_resource(original)!!;
    ui::Scene* scene=mem::new(ui::Scene); defer mem::free(scene); scene.reset_text()!!;
    ui::StyledGlyphInstance[8] instances; ui::StyledGlyphOp[16] operations;
    uint calls=backend::raster_calls;
    ui::StyledGlyphLineInfo background=prepare(scene,line,instances[..],operations[..],10,10,ui::GlyphLinePaintPass.BACKGROUND)!!;
    checks::check(!background.instances && background.operations==2 && backend::raster_calls==calls && !data.rasters && !scene.atlas.glyphs.anchor && !scene.atlas.glyphs.count,
        "Background pass emits two source style spans without any glyph raster/cache/Atlas publication");
    scene.styled_glyph_line({},operations[:background.operations])!!; checks::check(scene.count==2,"Prepared background pass executes without glyph instances"); scene.reset();
    instances[0].instance.placement.device_x=777; operations[0].start=777;
    checks::check(checks::@fault_is(prepare(scene,line,instances[:3],operations[..]),text::TEXT_FULL) && !data.rasters && backend::raster_calls==calls && instances[0].instance.placement.device_x==777 && operations[0].start==777,"Short instance capacity preserves both caller outputs before raster");
    checks::check(checks::@fault_is(prepare(scene,line,instances[..],operations[:0]),text::TEXT_FULL) && !data.rasters && backend::raster_calls==calls && instances[0].instance.placement.device_x==777,"Short operation capacity rejects before staging any raster");
    backend::raster_bad=1; ulong identity=text::next_glyph_snapshot_identity;
    checks::check(checks::@fault_is(prepare(scene,line,instances[..],operations[..]),text::TEXT_FAILED) && !data.rasters && !scene.atlas.glyphs.count && text::next_glyph_snapshot_identity==identity && operations[0].start==777,"Malformed late backend success publishes no line cache, Atlas, identity or copied output"); backend::raster_bad=0;
    scene.atlas.x=text::WIDTH-6; scene.atlas.y=text::HEIGHT-8; scene.atlas.shelf_height=0;
    checks::check(checks::@fault_is(prepare(scene,line,instances[..],operations[..]),text::TEXT_FULL) && !data.rasters && !scene.atlas.glyphs.count && scene.atlas.x==text::WIDTH-6 && scene.atlas.y==text::HEIGHT-8 && text::next_glyph_snapshot_identity==identity && instances[0].instance.placement.device_x==777,"Late second unique glyph shelf failure preserves all prepared state");
    scene.atlas.reset()!!; text::next_glyph_snapshot_identity=ulong::max-1;
    checks::check(checks::@fault_is(prepare(scene,line,instances[..],operations[..]),text::GLYPH_IDENTITY_EXHAUSTED) && !data.rasters && !scene.atlas.glyphs.count && text::next_glyph_snapshot_identity==ulong::max-1,"Late second raster identity admission rolls back the first staged glyph"); text::next_glyph_snapshot_identity=identity;
    ui::StyledGlyphLineInfo info=prepare(scene,line,instances[..],operations[..])!!;
    checks::check(info.instances==4 && info.measurements.width==48 && instances[0].instance.placement.device_x==10 && instances[0].instance.placement.device_y==31 && instances[1].instance.placement.device_x==22 &&
        instances[0].foreground.r==1 && instances[2].foreground.g==1 && data.rasters.count==2 && scene.atlas.glyphs.count==2,
        "Authored glyph positions use paint-time30px baseline21, copied styles and two unique raster keys");
    checks::check(operations[0].kind==ui::StyledGlyphOpKind.BACKGROUND && operations[1].kind==ui::StyledGlyphOpKind.BACKGROUND,"BOTH emits all source backgrounds before foreground operations");
    uint first_deco=uint::max; uint third_glyph=uint::max; uint glyph_count=0;
    foreach (i,op : operations[:info.operations])
    {
        if (op.kind==ui::StyledGlyphOpKind.UNDERLINE && first_deco==uint::max) first_deco=(uint)i;
        if (op.kind==ui::StyledGlyphOpKind.GLYPH && ++glyph_count==3) third_glyph=(uint)i;
    }
    checks::check(first_deco<third_glyph && glyph_count==4,"Finished underline stays interleaved before the next style glyph");
    calls=backend::raster_calls; uint x=scene.atlas.x;
    (void)prepare(scene,line,instances[..],operations[..],20,10)!!;
    checks::check(backend::raster_calls==calls && scene.atlas.x==x && instances[1].instance.placement.device_x==32,"Integer relocation reuses raster keys and Atlas sprites");
    runs[0].color={0,0,1,0.5f}; runs[1].color={1,1,0,0.5f};
    text::StyledTextLine recolored=service.shape_line("ABAB",20,runs[..])!!;
    (void)prepare(scene,recolored,instances[..],operations[..],20,10)!!;
    checks::check(backend::raster_calls==calls && scene.atlas.x==x && instances[0].foreground.b==1 && instances[2].foreground.r==1,"Foreground/opacity changes reuse physical glyph masks while copied packet colors change");
    ui::StyledGlyphLineInfo color_info=scene.prepare_styled_line_glyphs(recolored,instances[..],operations[..],20,10,30,1,text::TextAlignment.START,{},text::GlyphRasterMode.PREFER_COLR,0,ui::GlyphLinePaintPass.BOTH)!!;
    checks::check(backend::raster_calls==calls+2 && data.rasters.count==4,"COLR preference is a distinct physical raster key");
    scene.styled_glyph_line(instances[:color_info.instances],operations[:color_info.operations],0.5f)!!;
    calls=backend::raster_calls;
    (void)scene.prepare_styled_line_glyphs(recolored,instances[..],operations[..],20,10,30,1,text::TextAlignment.START,{},text::GlyphRasterMode.PREFER_COLR,0,ui::GlyphLinePaintPass.BOTH)!!;
    checks::check(backend::raster_calls==calls,"Repeated colored preparation hits the source-independent glyph cache");
    text::StyledTextLine forced=service.shape_line("ABAB",20,runs[..],{},text::line_force_width(8)!!)!!;
    ui::StyledGlyphLineInfo force_info=prepare(scene,forced,instances[..],operations[..])!!;
    checks::check(force_info.measurements.width==48 && instances[1].instance.placement.device_x==18 && instances[3].instance.placement.device_x==34,"Forced effective origins remain independent of original alignment width");
    forced.release()!!; recolored.release()!!; original.release()!!; line.release()!!; service.close()!!; system.clear()!!; system.close()!!;
    scene.reset(); scene.styled_glyph_line(instances[:force_info.instances],operations[:force_info.operations])!!;
    checks::check(scene.count>0,"Copied styled packet paints after source/layout/cache/service shutdown");
    scene.atlas.reset()!!; scene.reset();
    checks::check(checks::@fault_is(scene.styled_glyph_line(instances[:force_info.instances],operations[:force_info.operations]),text::STALE_GLYPH_SPRITE) && !scene.count,"Copied glyph packet expires on destination Atlas reset");
    glyph_raster_probe_checks::reset();
}
fn void authored_capture() @noinline
{
    glyph_raster_probe_checks::reset(); text::TextSystem system; system.init()!!; text::WindowTextSystem service; service.init(&system)!!;
    text::Font font=text::font("GPUI-C3-ShapedProbe")!!;
    text::TextRun[3] runs={{.length=1,.font=font,.color={1,0,0,1},.underline=text::decoration()!!},
        {.length=1,.font=font,.color={0,0,1,1}}, {.length=2,.font=font,.color={0,1,0,1},.underline=text::decoration()!!}};
    text::StyledTextLine line=service.shape_line("ABAB",20,runs[..])!!;
    text::TextLine original=line.layout()!!; (void)original.shaped_counts()!!;
    backend::RichProbe* probe=text::line_resource(original)!!.layout.state;
    probe.shape_counts.runs=2; probe.shape_counts.glyphs=2;
    probe.shape_runs[0]={0,0,1,20,false,false}; probe.shape_runs[1]={0,1,1,20,false,false};
    probe.shape_glyphs[0]={{2},{0,0},0,false}; probe.shape_glyphs[1]={{3},{24,0},2,false};
    ui::Scene* scene=mem::new(ui::Scene); defer mem::free(scene); scene.reset_text()!!;
    ui::StyledGlyphInstance[8] instances; ui::StyledGlyphOp[16] operations;
    ui::StyledGlyphLineInfo info=prepare(scene,line,instances[..],operations[..],0,0,ui::GlyphLinePaintPass.FOREGROUND)!!;
    checks::check(info.instances==2 && instances[0].foreground.r==1 && instances[1].foreground.g==1 && instances[1].instance.placement.device_x==24,"Authored ligature capture skips an entire style lying inside a glyph rather than splitting its mask");
    foreach (op : operations[:info.operations]) checks::check(op.kind!=ui::StyledGlyphOpKind.BACKGROUND,"Foreground pass excludes background operations");
    original.release()!!; line.release()!!;
    text::TextRun[2] combining={{.length=3,.font=font,.color={1,0,0,1},.underline=text::decoration()!!},{.length=1,.font=font,.color={0,1,0,1}}};
    line=service.shape_line("A\u0301B",20,combining[..])!!; original=line.layout()!!; (void)original.shaped_counts()!!;
    probe=text::line_resource(original)!!.layout.state;
    probe.shape_glyphs[1].position.x=0; probe.shape_glyphs[1].position.y=-2; probe.shape_glyphs[2].position.x=12;
    info=prepare(scene,line,instances[..],operations[..],0,0,ui::GlyphLinePaintPass.FOREGROUND)!!;
    checks::check(info.instances==3 && instances[0].foreground.r==1 && instances[1].foreground.r==1 && instances[2].foreground.g==1 &&
        instances[0].instance.placement.device_x==instances[1].instance.placement.device_x && instances[1].instance.placement.device_y==19,
        "Authored combining mark preserves shared X, baseline-relative Y and original UTF8 style bytes");
    original.release()!!; line.release()!!; service.close()!!; system.close()!!;
}
fn void run() @noinline
{
    cache_and_failures(); authored_capture();
    io::printn("Styled glyph V197 synthetic checks passed: source style transitions/partial glyph/combining/forced origins, background-only pass, exact raster keys, atomic prepare failures and source-independent packet lifetime");
}
