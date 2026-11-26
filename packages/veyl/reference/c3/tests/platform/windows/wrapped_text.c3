module native_wrapped_text_checks;
import text @public, platform::windows::dwrite @public, platform::windows::dwrite::slots @public, font_fixture, std::io, libc, ownership;
alias dw=module platform::windows::dwrite;
fn void check(bool condition,String message)
{ if (!condition) { io::eprintfn("NATIVE WRAPPED V145 FAILED: %s",message); libc::exit(1); } }
macro bool @fault_is(#expression,fault expected)
{ if (catch err=#expression) return err==expected; return false; }
fn ulong sum(text::Atlas* atlas,text::Run run)
{
    ulong result=0;
    for (uint y=0;y<run.pixel_height;y++) for (uint x=0;x<run.pixel_width;x++) result+=atlas.pixels[(run.y+y)*text::WIDTH+run.x+x];
    return result;
}
fn char sample(text::Atlas* atlas,text::Run run,int x,int y)
{
    int px=x+(int)run.offset_x; int py=y+(int)run.offset_y;
    if (px<0 || py<0 || (uint)px>=run.pixel_width || (uint)py>=run.pixel_height) return 0;
    return atlas.pixels[(run.y+(uint)py)*text::WIDTH+run.x+(uint)px];
}
fn void run()
{
    selection_checks();
    uint baseline=dw::live_objects;
    text::FontRegistry fonts; fonts.init()!!;
    text::FontFile file=text::font_bytes(&fonts,font_fixture::LIGATURE[..])!!;
    text::Font font=file.select("GPUI-C3-LigatureFont")!!;
    text::Atlas* atlas=mem::new(text::Atlas); defer mem::free(atlas); atlas.reset()!!;
    text::Run reference=atlas.prepare("AB",20,font)!!;
    text::WrappedRun wrapped=atlas.prepare_wrapped("ABAB",20,19,font)!!;
    io::printfn("Actual wrapped ligatures: %d rows, logical %.3fx%.3f, coverage %d vs %d",wrapped.plan.count,wrapped.run.width,wrapped.run.height,sum(atlas,wrapped.run),sum(atlas,reference));
    check(wrapped.plan.count==2 && wrapped.run.width==19 && wrapped.run.height==40 && sum(atlas,wrapped.run)==2*sum(atlas,reference) && sum(atlas,reference)>0,"Two actual preserved ligatures paint exactly once each");
    // Independent single-line mask, translated into each integer-height row.
    for (uint row=0;row<2;row++) for (uint y=0;y<20;y++) for (uint x=0;x<reference.pixel_width;x++)
    {
        char expected=atlas.pixels[(reference.y+y)*text::WIDTH+reference.x+x];
        char actual=atlas.pixels[(wrapped.run.y+row*20+y)*text::WIDTH+wrapped.run.x+x];
        check(actual==expected,"Wrapped pixels match original whole-ligature mask translated per row");
    }
    text::FontFeature[1] off={text::feature("liga",0)!!}; text::Font plain=font.with_features(text::font_features(off[..])!!)!!;
    text::WrappedRun separate=atlas.prepare_wrapped("ABAB",20,13,plain)!!;
    check(separate.plan.count==4 && separate.run.height==80 && sum(atlas,separate.run)==4*sum(atlas,atlas.prepare("A",20,plain)!!),"Disabled feature yields four independent painted rows");
    text::FontRun[2] runs={{2,font},{2,plain}};
    text::WrappedRun mixed=atlas.prepare_wrapped_runs("ABAB",20,19,runs[..])!!;
    check(mixed.plan.count==3 && mixed.run.height==60 && atlas.measure_wrapped_runs("ABAB",20,19,runs[..])!!.plan.count==3,"Mixed features retain one ligature and two simple clusters");
    text::WrappedRun tall=atlas.prepare_wrapped("ABAB",20,19,font,text::line_options(30)!!)!!;
    check(tall.run.height==60 && sum(atlas,tall.run)==2*sum(atlas,reference),"Explicit line height moves rows without changing glyph coverage");
    text::WrappedRun measured=atlas.measure_wrapped("ABAB",20,0,font)!!;
    check(measured.plan.count==2 && measured.run.width==0 && measured.run.height==40 && !measured.run.pixel_width,"Zero-width measurement preserves clusters and no pixels");
    sz count=atlas.wrapped_count;
    check(atlas.prepare_wrapped("ABAB",20,19,font)!!.run.x==wrapped.run.x && atlas.wrapped_count==count,"Native exact wrap cache repeat reuses placement");
    uint x=atlas.x; uint y=atlas.y;
    check(@fault_is(atlas.prepare_wrapped("ABAB",20,19,font,text::line_options(1024)!!),text::TEXT_FULL) && atlas.wrapped_count==count && atlas.x==x && atlas.y==y,"Raster height overflow leaves placement/cache unchanged");
    text::WrappedRun clamped=atlas.prepare_wrapped("ABAB",20,19,font,{},1)!!;
    check(clamped.plan.count==1 && clamped.plan.clamped && clamped.run.width==19 && clamped.run.height==20 && sum(atlas,clamped.run)==2*sum(atlas,reference),"Clamp retains overflowing original final row until truncation integration");
    text::WrappedRun words=atlas.prepare_wrapped("AB AB",20,25,font)!!;
    check(words.plan.count==2 && words.plan.rows[0].width==24 && sum(atlas,words.run)==2*sum(atlas,reference),"Whitespace stays with preceding row and paints no duplicate/drop");
    text::WrappedRun empty=atlas.prepare_wrapped("",20,19,font)!!;
    check(empty.plan.count==1 && empty.run.height==20 && !empty.run.pixel_width,"Empty wrapped line retains native height without publishing pixels");
    file.release()!!;
    check(@fault_is(atlas.prepare_wrapped("ABAB",20,19,font),ownership::STALE_HANDLE),"Cached wrap mask does not bypass stale source admission");
    atlas.reset()!!;
    text::FontFile bearing_file=text::font_bytes(&fonts,font_fixture::BEARING[..])!!;
    text::Font bearing=bearing_file.select("GPUI-C3-BearingFont")!!;
    text::Run b=atlas.prepare("B",20,bearing)!!;
    wrapped=atlas.prepare_wrapped("AB",20,13,bearing)!!;
    check(wrapped.run.offset_x>=5 && sum(atlas,b)>0,"Per-row ink measurement retains negative left bearing");
    for (int py=0;py<20;py++) for (int px=-6;px<16;px++) check(sample(atlas,wrapped.run,px,20+py)==sample(atlas,b,px,py),"Moved negative-bearing glyph matches independent original B including left ink");
    bearing_file.release()!!;
    fonts.close()!!;
    check(dw::live_objects==baseline,"Wrapped source/layout/glyph-analysis references balance");
    io::printn("Actual wrapped V145 CPU raster passed: preserved ligatures, no duplicate/drop, original-mask translations, font/features/height, cache/capacity/stale-source checks");
}
float[8] captured_x;
uint[8] captured_count;
ushort[8] captured_glyph;
float[8] captured_offset;
uint analysed;
dw::Object fake_analysis;
fn int fake_analyse(dw::Object* factory,dw::GlyphRun* glyphs,float scale,dw::Matrix* matrix,uint rendering,uint measuring,float x,float y,dw::Object** output)
{
    check(analysed<8,"Bounded analysis callbacks");
    captured_x[analysed]=x; captured_count[analysed]=glyphs.count; captured_glyph[analysed]=glyphs.indices[0];
    captured_offset[analysed]=glyphs.offsets ? ((dw::GlyphOffset*)glyphs.offsets)[0].advance : 0;
    analysed++; *output=&fake_analysis; return 0;
}
fn uint fake_release(dw::Object* object) => 0;
fn int fake_bounds(dw::Object* analysis,uint kind,dw::Rect* output) { *output={}; return 0; }
fn void selection_checks()
{
    uint baseline=dw::live_objects;
    ushort[4] ids={41,42,43,44}; float[4] advances={10,11,12,13};
    dw::GlyphOffset[4] offsets={{1,2},{3,4},{5,6},{7,8}};
    dw::GlyphRun run={.count=4,.size=20,.indices=&ids[0],.advances=&advances[0],.offsets=&offsets[0]};
    ushort[6] map={0,0,2,2,3,3}; dw::GlyphDescription description={.length=6,.clusters=&map[0]};
    char[6] included={0,0,1,1,0,0}; char[8192] selected;
    check(dw::select_row_glyphs(&run,&description,included[..],selected[..]) && !selected[0] && !selected[1] && selected[2] && !selected[3],"Cluster-map ranges include every glyph of selected source cluster");
    included[0]=1;
    check(!dw::select_row_glyphs(&run,&description,included[..],selected[..]),"Partial UTF16 selection of combined cluster rejects");
    included[0]=0; map[2]=4;
    check(!dw::select_row_glyphs(&run,&description,included[..],selected[..]),"Out-of-range native cluster map rejects");
    map[2]=2; description.position=1;
    check(!dw::select_row_glyphs(&run,&description,included[..],selected[..]),"Description source range cannot exceed UTF16 mask");
    description.position=0; advances[3]=bitcast(0x7fc00000U,float);
    check(!dw::select_row_glyphs(&run,&description,included[..],selected[..]),"Nonfinite unselected advances reject before native analysis");
    advances[3]=13; offsets[1].ascender=bitcast(0x7f800000U,float);
    check(!dw::select_row_glyphs(&run,&description,included[..],selected[..]),"Nonfinite glyph offsets reject");
    offsets[1].ascender=4; run.count=8193;
    check(!dw::select_row_glyphs(&run,&description,included[..],selected[..]),"Native glyph capacity rejects before pointer traversal");
    run.count=4;
    void*[100] factory_table; factory_table[slots::IDWRITEFACTORY_CREATEGLYPHRUNANALYSIS]=(void*)&fake_analyse;
    void*[100] analysis_table; analysis_table[2]=(void*)&fake_release;
    analysis_table[slots::IDWRITEGLYPHRUNANALYSIS_GETALPHATEXTUREBOUNDS]=(void*)&fake_bounds;
    dw::Object factory={&factory_table[0]}; fake_analysis.table=&analysis_table[0];
    dw::Callback callback={.factory=&factory,.included=&included[0],.included_length=6,.measuring=true};
    foreach (bool rtl : {false,true})
    {
        analysed=0; run.bidi=rtl ? 1 : 0;
        check(dw::row_glyphs(&callback,100,0,0,&run,&description)==0 && analysed==1 && captured_x[0]==(rtl ? 79 : 121) && captured_count[0]==1 && captured_glyph[0]==43 && captured_offset[0]==5,"Partial glyph run keeps advance-prefix origin, RTL sign, glyph ID and per-glyph offsets");
    }
    included={1,1,0,0,1,1}; run.bidi=0; analysed=0;
    check(dw::row_glyphs(&callback,100,0,0,&run,&description)==0 && analysed==2 && captured_count[0]==2 && captured_glyph[0]==41 && captured_count[1]==1 && captured_glyph[1]==44 && captured_x[1]==133 && captured_offset[1]==7,"Disjoint selected clusters preserve subrun counts and full original advances");
    check(dw::live_objects==baseline,"Private selected glyph analysis references balance");
}
