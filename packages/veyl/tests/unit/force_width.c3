// Pinned strict stored-order examples and explicit C3 geometry/paint policy.
module force_width_checks;
import text @public, ui, ownership, glyph_snapshot_checks, std::io;
alias checks=module glyph_snapshot_checks;
fn void positions(float[] source,float[] expected,float width=8)
{
    text::ShapedGlyph[] values=mem::new_array(text::ShapedGlyph,source.len); defer mem::free(values);
    foreach (i,x : source) values[i]={{(uint)i+1},{x,-2},(uint)i,false};
    text::apply_force_positions(values,width)!!;
    foreach (i,glyph : values) checks::check(glyph.position.x==expected[i] && glyph.position.y==-2 && glyph.index==i && glyph.id.value==i+1,"Strict force transform changes only glyph X in stored order");
}
fn void geometry(text::TextLine line)
{
    checks::check(line.force_width()!!.enabled && line.measurements()!!.width==48,"Force request retains original native line width");
    text::ShapedGlyph[4] raw; text::ShapedGlyph[4] effective;
    checks::check(line.copy_original_shaped_glyphs(0,raw[..])!!==4 && line.copy_shaped_glyphs(0,effective[..])!!==4,"Raw and effective glyph copies are separately available");
    foreach (i,glyph : effective) checks::check(raw[i].position.x==(float)i*12 && glyph.position.x==(float)i*8 && glyph.index==raw[i].index,"Raw retained origins stay unchanged while copied effective positions follow force width");
    text::ShapedLine* original=mem::new(text::ShapedLine); defer mem::free(original); *original=line.snapshot()!!;
    text::ShapedLine* projected=mem::new(text::ShapedLine); defer mem::free(projected); *projected=line.positioned_snapshot()!!;
    checks::check(original.width==48 && projected.width==48 && original.clusters[3].x==36 && projected.clusters[3].x==24 && line.positioned_bounds()!!.width==36,"Raw cluster snapshot and projected cluster snapshot are explicit and both preserve source width");
    checks::check(line.caret(1)!!.x==8 && line.caret(1,text::CaretAffinity.UPSTREAM)!!.x==12 && line.caret(4)!!.x==36,"Projected caret affinity distinguishes adjacent translated advance edges");
    text::TextHit hit=line.hit_text(4,5)!!;
    checks::check(hit.offset==0 && !hit.trailing && hit.inside && line.hit_text(7,5)!!.offset==1 && !line.hit_text(44,5)!!.inside,"Hit tests use projected scalar edges, deterministic logical-leading ties and projected inside intervals");
    text::Regions selected=line.selection_regions(1,3)!!;
    checks::check(selected.count==1 && selected.storage[0].x==8 && selected.storage[0].width==20,"Selection projects original scalar advances and unions overlaps without inventing a new line width");
    checks::check(checks::@fault_is(line.wrap(),text::FORCE_WIDTH_UNSUPPORTED) && checks::@fault_is(line.wrap_plan(20),text::FORCE_WIDTH_UNSUPPORTED),"Forced wrap rejects explicitly instead of silently using raw geometry");
    text::Atlas* atlas=mem::new(text::Atlas); defer mem::free(atlas); atlas.reset()!!;
    checks::check(checks::@fault_is(atlas.prepare_line(line),text::FORCE_WIDTH_UNSUPPORTED) && checks::@fault_is(atlas.prepare_line_region(line,0,20),text::FORCE_WIDTH_UNSUPPORTED),"Original native-Draw atlas path cannot silently paint unforced output");
}
fn void disabled(text::TextLine line)
{
    text::ShapedGlyph[8] raw; text::ShapedGlyph[8] effective;
    uint count=line.copy_original_shaped_glyphs(0,raw[..])!!;
    checks::check(line.copy_shaped_glyphs(0,effective[..])!!==count && !line.force_width()!!.enabled,"Force-disabled line keeps both views equivalent");
    foreach (i,glyph : raw[:count]) checks::check(glyph.position.x==effective[i].position.x && glyph.position.y==effective[i].position.y && glyph.index==effective[i].index,"Disabled force never rewrites copied physical positions");
    text::ShapedLine* a=mem::new(text::ShapedLine); text::ShapedLine* b=mem::new(text::ShapedLine); defer { mem::free(a); mem::free(b); }
    *a=line.snapshot()!!; *b=line.positioned_snapshot()!!;
    checks::check(a.width==b.width && a.count==b.count,"Disabled raw/projected snapshots have identical source measurements");
    foreach (i,cluster : a.clusters[:a.count]) checks::check(cluster.x==b.clusters[i].x && cluster.width==b.clusters[i].width,"Disabled cluster projection preserves exact original advance geometry");
}
fn void cache(text::TextSystem* system,text::FontId id)
{
    text::LineCache cache; cache.init(system)!!;
    text::TextLine plain=cache.layout_line("ABAB",20,id)!!;
    text::TextLine forced=cache.layout_line("ABAB",20,id,{},text::line_force_width(8)!!)!!;
    text::TextLine same=cache.layout_line("ABAB",20,id,{},text::line_force_width(8)!!)!!;
    checks::check(text::line_resource(forced)!!==text::line_resource(same)!! && text::line_resource(plain)!!!=text::line_resource(forced)!!,"Enabled force width participates in current-frame line cache identity"); same.release()!!;
    cache.finish_frame()!!;
    same=cache.layout_line("ABAB",20,id,{},text::line_force_width(8)!!)!!;
    checks::check(text::line_resource(forced)!!==text::line_resource(same)!!,"Previous-frame reuse preserves immutable effective glyph and raster identities"); same.release()!!;
    same=cache.layout_line("ABAB",20,id,{},text::line_force_width(9)!!)!!;
    checks::check(text::line_resource(forced)!!!=text::line_resource(same)!!,"Different force widths do not alias a cached line"); same.release()!!;
    text::WrappedLine wrapped=cache.layout_wrapped_line("ABAB",20,id,text::line_wrap(24)!!)!!;
    text::TextLine base=wrapped.unwrapped()!!;
    checks::check(!base.force_width()!!.enabled,"Wrapped cache always resolves a force-disabled base line"); base.release()!!; wrapped.release()!!;
    cache.close()!!; plain.release()!!; forced.release()!!;
}
fn void run()
{
    float[3] latin={0,8,16}; positions(latin[..],latin[..]);
    float[4] marks={0,0,0,8}; positions(marks[..],marks[..]);
    float[3] drift={0.5f,10.2f,19.8f}; float[3] corrected={0.5f,8,16}; positions(drift[..],corrected[..]);
    float[2] mark={0.5f,0.75f}; positions(mark[..],mark[..]);
    float[2] half={0,4}; positions(half[..],half[..]);
    float[2] over={0,4.01f}; float[2] over_expected={0,8}; positions(over[..],over_expected[..]);
    float[2] tolerance={1,9}; positions(tolerance[..],tolerance[..]);
    float[3] rtl={24,16,8}; float[3] rtl_expected={0,-8,-16}; positions(rtl[..],rtl_expected[..]);
    checks::check(checks::@fault_is(text::line_force_width(0),text::INVALID_TEXT) && checks::@fault_is(text::line_force_width(-1),text::INVALID_TEXT) && checks::@fault_is(text::line_force_width(bitcast(0x7fc00000U,float)),text::INVALID_TEXT),"Invalid enabled cell widths reject before construction");
    text::LineForceWidth ignored={false,73}; checks::check(!ignored.canonical()!!.width,"Disabled force canonicalizes its irrelevant width");
    text::ShapedGlyph[3] overflow={{{1},{0,0},0,false},{{2},{600000,0},1,false},{{3},{900000,0},2,false}};
    checks::check(checks::@fault_is(text::apply_force_positions(overflow[..],1000000),text::TEXT_FULL),"Derived base/mark positions exceeding the coordinate bound reject");
    text::TextLineData* data=mem::new(text::TextLineData); data.forced=mem::new(text::ForceLineData);
    defer { mem::free(data.forced); mem::free(data); }
    data.forced.count=65;
    for (uint i=0;i<65;i++) data.forced.scalars[i]={i,i+1,i,{(float)i*3,0,20},{(float)i*3+1,0,20}};
    checks::check(checks::@fault_is(text::force_regions(data,0,65),text::TEXT_FULL),"Projected disjoint selection capacity fails without truncation");
    data.forced.count=2; data.forced.scalars[0]={0,1,0,{12,0,20},{8,0,20}}; data.forced.scalars[1]={1,2,1,{8,0,20},{0,0,20}};
    checks::check(text::force_caret(data,1,text::CaretAffinity.DOWNSTREAM)!!.x==8 && text::force_hit(data,10,5).offset==0 && text::force_hit(data,9,5).offset==1,"RTL projected caret and tie policy use logical leading/trailing scalar endpoints");
    io::printn("Force-width V185 strict pinned transformation checks passed");
}
