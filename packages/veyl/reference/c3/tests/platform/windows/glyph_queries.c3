// Native stored-glyph queries over authored font fixtures; CPU/offscreen only.
module native_glyph_query_checks;
import text @public, fractional_text_checks, platform::windows::dwrite @public, platform::windows::dwrite::slots @public, font_fixture, ownership, std::io;
import native_stored_line_checks;
alias checks=module fractional_text_checks;
alias dw=module platform::windows::dwrite;
fn bool family_is(text::TextLine line,text::ShapedFontId font,String expected)
{ char[512] value; return (String)value[:line.copy_shaped_font_family(font,value[..])!!]==expected; }
fn void exact_geometry() @noinline
{
    uint baseline=dw::live_objects;
    text::FontRegistry registry; registry.init()!!; text::FontFile file=text::font_bytes(&registry,font_fixture::NARROW[..])!!;
    text::TextSystem system; system.init()!!; text::FontId id=system.font_id(file.select("GPUI-C3-TestFont")!!)!!;
    text::TextLine line=system.layout_line("AB",15.5f,id)!!;
    checks::check(line.index_for_x(9.3f)!!.found && line.index_for_x(9.3f)!!.index==1 && line.closest_index_for_x(4.65f)!!==0 && line.closest_index_for_x(4.651f)!!==1 && line.closest_index_for_x(9.301f)!!==2,"Native fractional stored origins preserve reverse search, exact midpoint ties and source final-length fallback");
    checks::check(checks::near(line.x_for_index(1)!!,9.3f) && checks::near(line.x_for_index(2)!!,18.6f) && checks::near(line.x_for_index(uint::max)!!,18.6f) && !line.font_id_for_index(2)!!.found && !line.index_for_x(18.6f)!!.found,"Native source width and arbitrary end/beyond byte offsets remain separate from native caret hits");
    line.release()!!;
    line=system.layout_line("ABAB",20,id,{},text::line_force_width(8)!!)!!;
    checks::check(checks::near(line.x_for_index(3)!!,24) && checks::near(line.measurements()!!.width,48) && line.index_for_x(47)!!.index==3 && !line.index_for_x(48)!!.found && line.closest_index_for_x(25)!!==4,"Native forced queries preserve effective8px origins with original48px source width"); line.release()!!;
    text::FontFile ligature=text::font_bytes(&registry,font_fixture::LIGATURE[..])!!;
    text::FontId ligature_id=system.font_id(ligature.select("GPUI-C3-LigatureFont")!!)!!;
    line=system.layout_line("AB",20,ligature_id)!!;
    checks::check(line.shaped_counts()!!.glyphs==1 && checks::near(line.x_for_index(1)!!,18) && !line.font_id_for_index(1)!!.found && line.closest_index_for_x(0.001f)!!==2,"Actual native GSUB ligature interiors select no invented glyph/font and retain source byte length"); line.release()!!;
    line=system.layout_line("A",20,id)!!;
    checks::check(line.closest_index_for_x(6)!!==0 && line.closest_index_for_x(6.001f)!!==1,"Native exactly-one-byte text applies strict advance midpoint fallback"); line.release()!!;
    line=system.layout_line("",20,id)!!;
    checks::check(line.index_for_x(-1)!!.found && !line.index_for_x(0)!!.found && line.closest_index_for_x(1)!!==0 && line.x_for_index(uint::max)!!==0 && !line.font_id_for_index(0)!!.found,"Native empty line uses source empty-glyph edges"); line.release()!!;
    system.close()!!; ligature.release()!!; file.release()!!; registry.close()!!;
    checks::check(dw::live_objects==baseline,"Native ordinary/forced/ligature/empty queries balance physical captures");
}
fn void physical_font_lifetime() @noinline
{
    uint baseline=dw::live_objects;
    text::FontRegistry registry; registry.init()!!; text::TextSystem system; system.init()!!;
    text::FontFile primary=text::font_bytes(&registry,font_fixture::ONLY_A[..])!!;
    text::FontFile fallback=text::font_bytes(&registry,font_fixture::ONLY_B[..])!!;
    text::WeakFontFile weak=primary.downgrade()!!;
    text::Font[1] targets={fallback.select("GPUI-C3-OnlyB")!!};
    text::FontFallbacks policy=text::font_fallback_sources(&registry,targets[..])!!;
    text::FontId id=system.font_id(primary.select("GPUI-C3-OnlyA")!!.with_fallbacks(policy)!!)!!;
    text::TextLine line=system.layout_line("AB",20,id)!!;
    text::LineFontResult a=line.font_id_for_index(0)!!; text::LineFontResult b=line.font_id_for_index(1)!!;
    checks::check(a.found && b.found && a.font.index!=b.font.index && family_is(line,a.font,"GPUI-C3-OnlyA") && family_is(line,b.font,"GPUI-C3-OnlyB") && checks::near(line.x_for_index(1)!!,12) && checks::near(line.x_for_index(2)!!,30),"Queried physical fonts identify actual authored primary/fallback faces rather than requested descriptor identity");
    text::TextLine clone=line.clone()!!; text::TextLine aliased=line; line.release()!!;
    checks::check(checks::@fault_is(aliased.font_id_for_index(0),ownership::STALE_HANDLE),"Copied query line handle aliases one checked lease");
    primary.release()!!; fallback.release()!!; policy.release()!!; system.clear()!!;
    checks::check(family_is(clone,b.font,"GPUI-C3-OnlyB") && clone.shaped_font(a.font)!!.glyph_count>0 && checks::@fault_is(system.close(),ownership::OWNERS_REMAIN),"Returned weak actual font survives caller files/policy release and service clear through an independent line owner");
    text::WeakTextLine font_line=b.font.line; clone.release()!!;
    checks::check(checks::@fault_is(font_line.upgrade(),ownership::STALE_HANDLE) && checks::@fault_is(weak.upgrade(),ownership::STALE_HANDLE),"Final retained query line releases physical font identities and original source pins");
    text::TextLine reused=system.layout_line("AB",20,system.font_id(text::font("Segoe UI")!!)!!)!!;
    checks::check(checks::@fault_is(reused.shaped_font(b.font),text::STALE_SHAPED_FONT),"Resource-slot reuse cannot revive an old returned physical-font identity"); reused.release()!!;
    system.close()!!; registry.close()!!;
    checks::check(dw::live_objects==baseline,"Native query weak-font and source ownership balances");
}
dw::Object* query_original;
uint query_draws,query_hits;
bool fail_query_draw;
fn int query_draw(dw::Object* ignored,void* context,dw::Callback* callback,float x,float y)
{
    query_draws++;
    if (fail_query_draw) return -2147467259;
    return ((dw::Draw)query_original.table[slots::IDWRITETEXTLAYOUT_DRAW])(query_original,context,callback,x,y);
}
fn int forbidden_position(dw::Object* ignored,uint offset,int trailing,float* x,float* y,dw::HitMetrics* hit)
{ query_hits++; return -2147467259; }
fn int forbidden_point(dw::Object* ignored,float x,float y,int* trailing,int* inside,dw::HitMetrics* hit)
{ query_hits++; return -2147467259; }
fn int forbidden_range(dw::Object* ignored,uint offset,uint length,float x,float y,dw::HitMetrics* output,uint capacity,uint* count)
{ query_hits++; return -2147467259; }
fn void capture_failures() @noinline
{
    uint baseline=dw::live_objects;
    text::FontRegistry registry; registry.init()!!; text::FontFile file=text::font_bytes(&registry,font_fixture::NARROW[..])!!;
    text::TextSystem system; system.init()!!; text::TextLine line=system.layout_line("AB",20,system.font_id(file.select("GPUI-C3-TestFont")!!)!!)!!;
    dw::Layout* native=text::line_resource(line)!!.layout.state; query_original=native.layout;
    void*[slots::IDWRITETEXTLAYOUT_HITTESTTEXTRANGE+1] table;
    table[slots::IDWRITETEXTLAYOUT_DRAW]=(void*)&query_draw;
    table[slots::IDWRITETEXTLAYOUT_HITTESTTEXTPOSITION]=(void*)&forbidden_position;
    table[slots::IDWRITETEXTLAYOUT_HITTESTPOINT]=(void*)&forbidden_point;
    table[slots::IDWRITETEXTLAYOUT_HITTESTTEXTRANGE]=(void*)&forbidden_range;
    dw::Object shim={&table[0]}; native.layout=&shim; query_draws=0; query_hits=0; fail_query_draw=true;
    uint before=dw::live_objects;
    checks::check(checks::@fault_is(line.index_for_x(0),text::TEXT_FAILED) && checks::@fault_is(line.closest_index_for_x(0),text::TEXT_FAILED) &&
        checks::@fault_is(line.x_for_index(0),text::TEXT_FAILED) && checks::@fault_is(line.font_id_for_index(0),text::TEXT_FAILED) && query_draws==4 && dw::live_objects==before,
        "Every query propagates failed original Draw capture without publishing physical faces");
    fail_query_draw=false;
    checks::check(line.index_for_x(12)!!.index==1 && line.closest_index_for_x(6)!!==0 && line.x_for_index(1)!!==12 && line.font_id_for_index(1)!!.found && query_draws==5 && !query_hits,
        "Successful retry captures original layout once; every stored query reuses it without native caret/point/range calls");
    native.layout=query_original; query_original=null;
    line.release()!!; system.close()!!; file.release()!!; registry.close()!!;
    checks::check(dw::live_objects==baseline,"Native failed/retried query capture balances physical resources");
}
fn void length_views() @noinline
{
    uint baseline=dw::live_objects;
    text::FontRegistry registry; registry.init()!!;
    text::FontFile file=text::font_bytes(&registry,font_fixture::NARROW[..])!!;
    text::TextSystem system; system.init()!!;
    text::TextLine original=system.layout_line("ABAB",20,system.font_id(file.select("GPUI-C3-TestFont")!!)!!,{},text::line_force_width(8)!!)!!;
    text::ShapedGlyph[4] before,after;
    (void)original.copy_shaped_glyphs(0,before[..])!!;
    uint objects=dw::live_objects;
    text::TextLine view=original.with_len(1)!!;
    checks::check(view.length()!!==1 && original.length()!!==4 && view.closest_index_for_x(49)!!==1 && view.closest_index_for_x(24)!!==3 && view.closest_index_for_x(24.001f)!!==1,"Stored glyph at the width midpoint wins before exactly-one logical byte end fallback");
    checks::check(view.index_for_x(23)!!.index==2 && view.font_id_for_index(3)!!.found && view.x_for_index(3)!!==24,"Metadata override never clamps stored glyph indices or physical fonts to reported length");
    text::TextLine long_view=view.with_len(uint::max)!!;
    checks::check(long_view.closest_index_for_x(49)!!==uint::max && long_view.copy_shaped_glyphs(0,after[..])!!==4 && dw::live_objects==objects,"Length-only queries reuse the captured physical layout without native object allocation");
    foreach (i,glyph : before) checks::check(glyph.id.value==after[i].id.value && glyph.index==after[i].index && glyph.position.x==after[i].position.x && glyph.position.y==after[i].position.y,"Every original forced glyph remains byte-for-byte geometrically equivalent");
    text::Caret end=original.caret(4)!!;
    original.release()!!; view.release()!!; file.release()!!; system.clear()!!;
    checks::check(long_view.caret(4)!!.x==end.x && long_view.caret(4)!!.y==end.y && long_view.caret(4)!!.height==end.height && long_view.shaped_counts()!!.glyphs==4,"Final length view owns original physical font and forced geometry after caller release/reset");
    long_view.release()!!; system.close()!!; registry.close()!!;
    checks::check(dw::live_objects==baseline,"Length-view source pins, physical capture and native layout release exactly once");
}
fn void run()
{
    exact_geometry(); physical_font_lifetime(); capture_failures(); length_views(); native_stored_line_checks::run();
    io::printn("Stored glyph V194 native checks passed: fractional source order, midpoint/ligature/forced/empty edges and actual primary/fallback weak-font lifetimes");
}
