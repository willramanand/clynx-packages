// Authored stored-order query fixtures; synthetic backend evidence only.
module glyph_query_probe_checks;
import text @public, text::backend @public, fractional_text_checks, ownership, std::io;
alias checks=module fractional_text_checks;
alias backend=module text::backend;
fn void all_fail(text::TextLine line,fault expected)
{
    checks::check(checks::@fault_is(line.index_for_x(0),expected) && checks::@fault_is(line.closest_index_for_x(0),expected) &&
        checks::@fault_is(line.x_for_index(0),expected) && checks::@fault_is(line.font_id_for_index(0),expected),"All stored queries reject invalid capture/parent state before returning a value");
}
fn void order_and_edges() @noinline
{
    text::TextSystem system; system.init()!!;
    text::FontId id=system.font_id(text::font("GPUI-C3-ShapedProbe")!!)!!;
    text::TextLine line=system.layout_line("ABAB",20,id)!!;
    (void)line.shaped_counts()!!;
    backend::RichProbe* probe=text::line_resource(line)!!.layout.state;
    float[4] origins={0,10,10,30};
    foreach (i,x : origins) probe.shape_glyphs[i].position.x=x;
    checks::check(line.index_for_x(10)!!.index==2 && line.closest_index_for_x(10)!!==1,"Duplicate origins preserve reverse-last versus forward-first source scans");
    checks::check(line.closest_index_for_x(5)!!==0 && line.closest_index_for_x(5.001f)!!==1 && line.closest_index_for_x(30.001f)!!==4,"Midpoint ties select previous and exhausted multi-byte text returns full length without a final midpoint");
    checks::check(line.index_for_x(-1)!!.found && !line.index_for_x(-1)!!.index && line.index_for_x(47)!!.index==3 && !line.index_for_x(48)!!.found && !line.index_for_x(1000000)!!.found,"Finite negative X, exact stored-width edge and beyond-width absence preserve source behavior");
    checks::check(line.x_for_index(2)!!==10 && line.x_for_index(4)!!==48 && line.x_for_index(uint::max)!!==48 && !line.font_id_for_index(4)!!.found && !line.font_id_for_index(uint::max)!!.found,"Exact/past-end arbitrary uint byte inputs return stored width and absent font");
    // RTL metadata does not reorder either scan; authored decreasing byte IDs
    // deliberately differ from native caret/logical-cluster interpretations.
    foreach (i,&run : probe.shape_runs[:4]) { run.rtl=true; probe.shape_glyphs[i].index=3-(uint)i; probe.shape_glyphs[i].position.x=(float)i*10; }
    checks::check(line.index_for_x(25)!!.index==1 && line.closest_index_for_x(15)!!==2 && line.x_for_index(0)!!==0 && line.x_for_index(2)!!==0,"RTL/decreasing source indices retain exact stored scan order");
    foreach (i,&glyph : probe.shape_glyphs[:4]) { glyph.index=(uint)i; glyph.position.x=(float)i*10; }
    uint[4] firsts={2,0,3,1}; probe.shape_counts.fonts=2;
    foreach (i,&run : probe.shape_runs[:4]) { run.first=firsts[i]; run.font=i ? 0 : 1; }
    checks::check(line.index_for_x(25)!!.index==1 && line.closest_index_for_x(15)!!==2 && line.x_for_index(0)!!==20 && line.font_id_for_index(0)!!.font.index==1,"Run order is preserved even when run spans do not follow flat glyph-array order");
    text::LineFontResult font=line.font_id_for_index(0)!!;
    text::TextLine clone=line.clone()!!; text::TextLine aliased=line; line.release()!!;
    all_fail(aliased,ownership::STALE_HANDLE); system.clear()!!;
    checks::check(font.found && clone.shaped_font(font.font)!!.glyph_count==512 && clone.font_id_for_index(0)!!.font.index==1,"Returned physical font is weak but remains valid through independent line clone and font clear");
    text::WeakTextLine weak=font.font.line; clone.release()!!;
    checks::check(checks::@fault_is(weak.upgrade(),ownership::STALE_HANDLE),"Query font identity expires after the final retained line owner");
    id=system.font_id(text::font("GPUI-C3-ShapedProbe")!!)!!;
    text::TextLine empty=system.layout_line("",20,id)!!;
    checks::check(empty.index_for_x(-1)!!.found && !empty.index_for_x(0)!!.found && empty.closest_index_for_x(-1)!!==0 && empty.closest_index_for_x(1)!!==0 && empty.x_for_index(uint::max)!!==0 && !empty.font_id_for_index(0)!!.found,"Empty zero-width layout preserves negative-X present0 and all other source empty edges"); empty.release()!!;
    text::TextLine unicode=system.layout_line("é",20,id)!!;
    checks::check(unicode.closest_index_for_x(0.01f)!!==2 && unicode.x_for_index(1)!!==24 && !unicode.font_id_for_index(1)!!.found,"Multibyte one-glyph text uses byte length and accepts an interior UTF8 byte offset"); unicode.release()!!;
    text::TextLine ligature=system.layout_line("AB",20,id)!!; (void)ligature.shaped_counts()!!;
    probe=text::line_resource(ligature)!!.layout.state; probe.shape_counts={1,1,1};
    checks::check(ligature.closest_index_for_x(0.01f)!!==2 && ligature.x_for_index(1)!!==24 && !ligature.font_id_for_index(1)!!.found,"Ligature-interior byte queries do not invent interpolated glyph origins or fonts"); ligature.release()!!;
    text::FontId metric=system.font_id(text::font("GPUI-C3-MetricsProbe")!!)!!;
    text::TextLine one=system.layout_line("m",20,metric)!!;
    checks::check(one.closest_index_for_x(10)!!==0 && one.closest_index_for_x(10.001f)!!==1 && one.closest_index_for_x(0.01f)!!==0,"Exactly one UTF8 byte uses the strict stored-width midpoint fallback"); one.release()!!;
    text::TextLine forced=system.layout_line("ABAB",20,id,{},text::line_force_width(8)!!)!!;
    checks::check(forced.x_for_index(3)!!==24 && forced.measurements()!!.width==48 && forced.index_for_x(47)!!.index==3 && !forced.index_for_x(48)!!.found && forced.closest_index_for_x(25)!!==4,"Forced queries use effective positions while preserving the original width/end threshold"); forced.release()!!;
    system.close()!!;
}
fn void failures() @noinline
{
    text::TextSystem system; system.init()!!; text::FontId id=system.font_id(text::font("GPUI-C3-ShapedProbe")!!)!!;
    text::TextLine line=system.layout_line("AéB",20,id)!!;
    uint captures=backend::shape_capture_calls;
    float[3] bad={bitcast(0x7fc00000U,float),bitcast(0x7f800000U,float),bitcast(0xff800000U,float)};
    foreach (x : bad) checks::check(checks::@fault_is(line.index_for_x(x),text::INVALID_TEXT) && checks::@fault_is(line.closest_index_for_x(x),text::INVALID_TEXT),"Nonfinite X rejects explicitly before capture");
    checks::check(backend::shape_capture_calls==captures,"Invalid X never triggers native physical capture");
    backend::shape_fail_capture=true; all_fail(line,text::TEXT_FAILED); backend::shape_fail_capture=false;
    backend::shape_full_capture=true; all_fail(line,text::TEXT_FULL); backend::shape_full_capture=false;
    (void)line.shaped_counts()!!;
    backend::RichProbe* probe=text::line_resource(line)!!.layout.state;
    backend::ShapeRun saved_run=probe.shape_runs[1]; text::ShapedGlyph saved_glyph=probe.shape_glyphs[1];
    probe.shape_runs[1].font_size=bitcast(0x7fc00000U,float); all_fail(line,text::TEXT_FAILED); probe.shape_runs[1]=saved_run;
    probe.shape_runs[1].first=0; all_fail(line,text::TEXT_FAILED); probe.shape_runs[1]=saved_run;
    probe.shape_runs[1].count=uint::max; all_fail(line,text::TEXT_FAILED); probe.shape_runs[1]=saved_run;
    probe.shape_runs[1].font=2; all_fail(line,text::TEXT_FAILED); probe.shape_runs[1]=saved_run;
    probe.shape_glyphs[1].index=2; all_fail(line,text::TEXT_FAILED); probe.shape_glyphs[1]=saved_glyph;
    probe.shape_glyphs[1].id.value=512; all_fail(line,text::TEXT_FAILED); probe.shape_glyphs[1]=saved_glyph;
    probe.shape_glyphs[1].position.x=bitcast(0x7fc00000U,float); all_fail(line,text::TEXT_FAILED); probe.shape_glyphs[1]=saved_glyph;
    backend::shape_fail_info=true; all_fail(line,text::TEXT_FAILED); backend::shape_fail_info=false;
    probe.shape_counts.glyphs=text::SHAPED_GLYPH_LIMIT+1; all_fail(line,text::TEXT_FULL); probe.shape_counts.glyphs=3;
    float width=text::line_resource(line)!!.layout.metrics.trailing_width;
    text::line_resource(line)!!.layout.metrics.trailing_width=-1; all_fail(line,text::TEXT_FAILED); text::line_resource(line)!!.layout.metrics.trailing_width=width;
    uint thread=system.thread; system.thread++; all_fail(line,text::WRONG_THREAD); system.thread=thread;
    text::TextSystem moved=system; text::TextLine moved_parent=line; moved_parent.system=&moved; all_fail(moved_parent,text::TEXT_SYSTEM_MOVED);
    uint opened=backend::retained_open_calls; uint configured=backend::retained_configure_calls; uint clusters=backend::retained_cluster_calls;
    checks::check(line.index_for_x(0)!!.found && line.x_for_index(2)!!==24 && line.font_id_for_index(1)!!.found && line.closest_index_for_x(6)!!==0 &&
        backend::retained_open_calls==opened && backend::retained_configure_calls==configured && backend::retained_cluster_calls==clusters,"Retry after invalid backend state reuses original native layout without reopen/configure/cluster recomputation");
    line.release()!!; system.close()!!;
}
fn void run()
{
    order_and_edges(); failures();
    io::printn("Stored glyph V194 synthetic checks passed: exact ordered/RTL/duplicate/midpoint/UTF8/forced queries, physical weak fonts and invalid backend/parent guards");
}
