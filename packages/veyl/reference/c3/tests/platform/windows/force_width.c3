// Original DirectWrite captures remain immutable; independent scalar transform
// and actual late native raster failures exercise the retained line bridge.
module native_force_width_checks;
import text @public, ui, platform::windows::dwrite @public, font_fixture, force_width_checks, glyph_snapshot_checks, std::math, std::io;
alias dw=module platform::windows::dwrite;
alias checks=module glyph_snapshot_checks;
dw::Alpha original_alpha; uint alphas; uint fail_at;
fn int alpha(dw::Object* object,uint kind,dw::Rect* bounds,char* bytes,uint length)
{ int result=original_alpha(object,kind,bounds,bytes,length); alphas++; return alphas==fail_at ? -2147467259 : result; }
fn void independent_positions(text::TextLine line,float cell)
{
    text::ShapedCounts counts=line.shaped_counts()!!;
    text::ShapedGlyph[] raw=mem::new_array(text::ShapedGlyph,counts.glyphs); text::ShapedGlyph[] forced=mem::new_array(text::ShapedGlyph,counts.glyphs);
    defer { mem::free(raw); mem::free(forced); }
    (void)line.copy_original_shaped_glyphs(0,raw)!!; (void)line.copy_shaped_glyphs(0,forced)!!;
    uint cells=0; float previous=0; float actual=0;
    foreach (i,glyph : raw)
    {
        float expected=glyph.position.x;
        if (!i || glyph.position.x-previous>cell/2)
        {
            float target=(float)cells*cell;
            if (math::abs(expected-target)>1) expected=target;
            cells++; previous=glyph.position.x; actual=expected;
        }
        else { expected=actual+glyph.position.x-previous; }
        checks::check(math::abs(forced[i].position.x-expected)<0.00001f && forced[i].position.y==glyph.position.y && forced[i].index==glyph.index && forced[i].id.value==glyph.id.value,"Independent stored-order calculation matches effective glyphs without changing native source provenance/Y");
    }
    dw::Layout* source=text::line_resource(line)!!.layout.state;
    foreach (i,glyph : raw) checks::check(source.shaped.glyphs[i].position.x==glyph.position.x,"Original private native capture remains unchanged after forced copy/geometry queries");
}
fn void run() @noinline
{
    uint baseline=dw::live_objects;
    text::FontRegistry fonts; fonts.init()!!; text::FontFile file=text::font_bytes(&fonts,font_fixture::NARROW[..])!!;
    text::TextSystem system; system.init()!!; text::FontId id=system.font_id(file.select("GPUI-C3-TestFont")!!)!!;
    text::TextLine plain=system.layout_line("ABAB",20,id)!!; force_width_checks::disabled(plain); plain.release()!!;
    text::TextLine empty=system.layout_line("",20,id,{},text::line_force_width(8)!!)!!;
    checks::check(!empty.positioned_bounds()!!.width && empty.caret(0)!!.height>0 && !empty.hit_text(0,0)!!.inside && !empty.selection_regions(0,0)!!.count,"Empty forced line has original empty geometry and no fabricated cells"); empty.release()!!;
    force_width_checks::cache(&system,id);
    text::TextLine line=system.layout_line("ABAB",20,id,{},text::line_force_width(8)!!)!!;
    force_width_checks::geometry(line); independent_positions(line,8);
    ui::Scene* scene=mem::new(ui::Scene); defer mem::free(scene); scene.reset_text()!!;
    ui::GlyphInstance[4] instances; instances[0].placement.device_x=777;
    original_alpha=dw::glyph_raster_api.alpha; dw::glyph_raster_api.alpha=&alpha; alphas=0; fail_at=2;
    uint live=dw::live_objects; ulong identity=text::next_glyph_snapshot_identity;
    checks::check(checks::@fault_is(scene.prepare_line_glyphs(line,instances[..],10,10),text::TEXT_FAILED) && alphas==2 && dw::live_objects==live && !text::line_resource(line)!!.rasters && !scene.atlas.glyphs.count && text::next_glyph_snapshot_identity==identity && instances[0].placement.device_x==777,"Second distinct native mask failure rolls back already extracted first mask, resource cache, atlas and outputs");
    fail_at=0; alphas=0; (void)scene.prepare_line_glyphs(line,instances[..],10,10)!!;
    checks::check(alphas==2 && dw::live_objects==live,"Successful batch extracts each exact physical glyph/raster key once");
    alphas=0; (void)scene.prepare_line_glyphs(line,instances[..],18,10)!!;
    checks::check(!alphas && instances[1].placement.device_x==26,"Integer relocation uses stable per-line resources without another native raster");
    dw::glyph_raster_api.alpha=original_alpha;
    text::FontId system_font=system.font_id(text::font("Segoe UI")!!)!!;
    String[3] sources={"אבגד","a\u0301b","กี"};
    foreach (value : sources)
    {
        text::TextLine complex=system.layout_line(value,20,system_font,{},text::line_force_width(8)!!)!!;
        independent_positions(complex,8);
        foreach (i,byte : value) if ((byte&0xc0)!=0x80) (void)complex.caret((uint)i)!!;
        (void)complex.caret((uint)value.len)!!; (void)complex.selection_regions(0,(uint)value.len)!!;
        complex.release()!!;
    }
    text::FontFile colored=text::font_bytes(&fonts,font_fixture::COLOR[..])!!;
    text::TextLine ligature=system.layout_line("ABAB",20,system.font_id(colored.select("GPUI-C3-ColorFont")!!)!!,{},text::line_force_width(8)!!)!!;
    text::ShapedGlyph[2] glyphs; checks::check(ligature.copy_shaped_glyphs(0,glyphs[..])!!==2 && glyphs[1].position.x==8 && ligature.measurements()!!.width==36,"Two shaped ligatures consume two detected bases while original source width stays36");
    independent_positions(ligature,8); ligature.release()!!; colored.release()!!;
    line.release()!!; file.release()!!; system.close()!!; fonts.close()!!;
    checks::check(dw::live_objects==baseline,"Per-line raster packets retain no native references after original owners close");
    scene.glyph_line(instances[..],{0.1f,0.2f,0.3f,0.4f})!!;
    checks::check(scene.count==4,"Actual forced sprite instances paint after original line/font/system closure");
    io::printn("Native force-width V185 raw/effective geometry, ligature/combining/RTL and atomic raster bridge checks passed");
}
