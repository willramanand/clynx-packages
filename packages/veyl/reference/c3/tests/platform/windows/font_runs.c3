module native_run_checks;
import text @public, text::backend @public, platform::windows::dwrite @public, platform::windows::dwrite::slots @public;
import font_fixture, gpui, ui, ui::elements @public, ownership, std::io, std::math, libc;
alias dw=module platform::windows::dwrite;
alias slots=module platform::windows::dwrite::slots;
alias el=module ui::elements;
fn void check(bool condition,String message)
{ if (!condition) { io::eprintfn("NATIVE RUN V140 FAILED: %s",message); libc::exit(1); } }
macro bool @fault_is(#expression,fault expected)
{ if (catch err=#expression) return err == expected; return false; }
fn ulong ink(text::Atlas* atlas,text::Run run)
{
    ulong result=0;
    for (uint y=0;y<run.pixel_height;y++) for (uint x=0;x<run.pixel_width;x++) result+=(ulong)atlas.pixels[(run.y+y)*text::WIDTH+run.x+x]*(ulong)(1+x);
    return result;
}
fn void shaping()
{
    uint baseline=dw::live_objects;
    text::FontRegistry registry; registry.init()!!;
    text::FontFile narrow=text::font_bytes(&registry,font_fixture::NARROW[..])!!;
    text::FontFile wide=text::font_bytes(&registry,font_fixture::WIDE[..])!!;
    text::FontFile features=text::font_bytes(&registry,font_fixture::FEATURES[..])!!;
    text::Font a=narrow.select("GPUI-C3-TestFont")!!; text::Font b=wide.select("GPUI-C3-TestFont")!!;
    text::Atlas* atlas=mem::new(text::Atlas); defer mem::free(atlas); atlas.reset()!!;
    text::FontRun[2] mixed={{1,a},{1,b}}; text::FontRun[2] reverse={{1,b},{1,a}};
    text::Run first=atlas.prepare_runs("AB",20,mixed[..])!!; text::Run second=atlas.prepare_runs("AB",20,reverse[..])!!;
    check(math::abs(first.width-30)<0.01 && math::abs(second.width-30)<0.01 && ink(atlas,first)>0 && ink(atlas,first) != ink(atlas,second),"Mixed original same-family files select distinct advances/outlines in one layout");
    check(atlas.count == 2 && atlas.string_count == 2 && atlas.prepare_runs("AB",20,mixed[..])!!.x == first.x && atlas.count == 2,"Full run identities separate masks and exact repeat reuses copied text");
    check(math::abs(atlas.measure_runs("AB",20,mixed[..])!!.width-30)<0.01 && math::abs(atlas.caret_runs("AB",20,1,mixed[..])!!.x-12)<0.01 && math::abs(atlas.caret_runs("AB",20,1,reverse[..])!!.x-18)<0.01,"Rich measure and caret use the shared mixed-font layout");
    check(atlas.hit_runs("AB",20,8,10,mixed[..])!!.offset == 1 && atlas.hit_runs("AB",20,8,10,reverse[..])!!.offset == 0,"Hit thresholds follow selected span advances");
    text::Regions selection=atlas.selection_runs("AB",20,1,2,mixed[..])!!;
    check(selection.count == 1 && math::abs(selection.storage[0].width-18)<0.01,"Selection region follows second font advance");
    text::Run crop=atlas.prepare_runs_region("AB",20,10,12,mixed[..])!!;
    check(crop.span == 12 && math::abs(crop.width-first.width)<0.01,"Mixed crop preserves complete-line advance");
    text::Font primary=features.select("GPUI-C3-FeatureFont")!!;
    text::Font off=primary.with_features(text::disable_ligatures())!!;
    text::FontFeature[1] ss={text::feature("ss01")!!};
    text::Font styled=off.with_features(text::font_features(ss[..])!!)!!;
    text::FontRun[2] selected={{1,off},{1,styled}};
    check(math::abs(atlas.prepare_runs("AB",20,selected[..])!!.width-30)<0.01 && math::abs(atlas.caret_runs("AB",20,1,selected[..])!!.x-12)<0.01,"Different feature values apply to only their own ranges");
    text::FontRun[16] maximum;
    foreach (i,&entry : maximum) *entry={1,i%2 ? b : a};
    check(math::abs(atlas.prepare_runs("ABABABABABABABAB",20,maximum[..])!!.width-240)<0.01,"All sixteen distinct font spans shape at inclusive capacity");
    // Actual UTF8/UTF16 ranges: supplementary scalar consumes four bytes/two units.
    text::FontRun[3] unicode_runs={{1,primary},{4,off},{1,styled}};
    text::backend::Layout layout;
    check(layout.open_runs("A\U0001f600B",20,text::font_runs("A\U0001f600B",unicode_runs[..])!!),"Actual supplementary range layout opens");
    dw::Layout* state=layout.state; dw::Object* typography; dw::TextRange range;
    int status=((dw::GetTypography)state.layout.table[slots::IDWRITETEXTLAYOUT_GETTYPOGRAPHY])(state.layout,3,&typography,&range);
    check(dw::acquired(status,typography) && range.start == 3 && range.length == 1,"Final run begins at native UTF16 offset three");
    dw::release(&typography); layout.close();
    // A late missing primary family must unwind already acquired earlier runs.
    text::FontRun[3] failed={{1,a},{1,b},{1,text::font("GPUI-C3-MISSING-FAMILY-V140")!!}};
    sz count=atlas.count; sz strings=atlas.string_count; uint x=atlas.x; uint y=atlas.y;
    check(@fault_is(atlas.prepare_runs("ABA",20,failed[..]),text::TEXT_FAILED) && atlas.count == count && atlas.string_count == strings && atlas.x == x && atlas.y == y,"Late native font failure leaves atlas placement/cache/text unchanged");
    text::WeakFontFile weak=wide.downgrade()!!;
    check(layout.open_runs("AB",20,text::font_runs("AB",mixed[..])!!),"Native layout acquires all font sources");
    wide.release()!!;
    text::FontFile pin=weak.upgrade()!!; pin.release()!!;
    layout.close();
    check(@fault_is(weak.upgrade(),ownership::STALE_HANDLE) && @fault_is(atlas.prepare_runs("AB",20,mixed[..]),ownership::STALE_HANDLE),"Every range pins source until native close; stale source rejects cached pixels");
    narrow.release()!!; features.release()!!; registry.close()!!;
    check(dw::live_objects == baseline,"Actual mixed-font success/failure references return to baseline");
}
uint calls,fail_call; dw::TextRange captured;
fn int set_collection(dw::Object* layout,dw::Object* collection,dw::TextRange range)
{ calls++; captured=range; return calls == fail_call ? -2147467259 : 0; }
fn int set_family(dw::Object* layout,ushort* family,dw::TextRange range)
{ calls++; captured=range; return calls == fail_call ? -2147467259 : 0; }
fn int set_face(dw::Object* layout,uint value,dw::TextRange range)
{ calls++; captured=range; return calls == fail_call ? -2147467259 : 0; }
fn void failures()
{
    void*[100] table;
    table[slots::IDWRITETEXTLAYOUT_SETFONTCOLLECTION]=(void*)&set_collection;
    table[slots::IDWRITETEXTLAYOUT_SETFONTFAMILYNAME]=(void*)&set_family;
    table[slots::IDWRITETEXTLAYOUT_SETFONTWEIGHT]=(void*)&set_face;
    table[slots::IDWRITETEXTLAYOUT_SETFONTSTYLE]=(void*)&set_face;
    table[slots::IDWRITETEXTLAYOUT_SETFONTSTRETCH]=(void*)&set_face;
    dw::Object layout={&table[0]}; ushort[2] family={'A',0};
    for (uint i=0;i<=5;i++)
    {
        calls=0; fail_call=i;
        check(dw::apply_run(&layout,null,&family[0],text::font()!!,{7,9}) == (i == 0) && calls == (i ? i : 5) && captured.start == 7 && captured.length == 9,"Each real private ranged setter propagates failure at its first failing call");
    }
}
fn void? draw(el::Tree* tree,text::FontRun[] runs)
{
    tree.@frame({0,0,100,40},el::box((el::Key)1,0).column(0,0).align(el::Align.START);el::Frame frame)
    {
        (void)frame.add(frame.root()!,el::box((el::Key)2,0).height(el::content()).shaped_label("AB",20,ui::rgb(0xffffff)).font_runs(runs))!;
        frame.finish()!;
    }!;
}
fn void frames()
{
    uint baseline=dw::live_objects;
    text::FontRegistry registry; registry.init()!!;
    text::FontFile narrow=text::font_bytes(&registry,font_fixture::NARROW[..])!!; text::FontFile wide=text::font_bytes(&registry,font_fixture::WIDE[..])!!;
    text::FontRun[2] runs={{1,narrow.select("GPUI-C3-TestFont")!!},{1,wide.select("GPUI-C3-TestFont")!!}};
    gpui::App app; app.init()!!; el::Tree tree; tree.init(&app)!!;
    draw(&tree,runs[..])!!;
    check(tree.quads()!!.len == 1 && math::abs(tree.state.scene.atlas.cache[0].run.width-30)<0.01,"Static Frame renders mixed line through production atlas");
    el::Key[2] path={(el::Key)1,(el::Key)2}; el::ElementId previous=tree.find(path[..])!!;
    uint prior_x=tree.state.scene.atlas.cache[0].run.x;
    runs[1].font=text::font("GPUI-C3-MISSING-FAMILY-V140")!!;
    check(@fault_is(draw(&tree,runs[..]),text::TEXT_FAILED) && tree.find(path[..])!!.equals(previous) && tree.state.scene.atlas.cache[0].run.x == prior_x,"Failed native span preserves committed Frame and atlas");
    tree.close()!!; app.close()!!; narrow.release()!!; wide.release()!!; registry.close()!!;
    check(dw::live_objects == baseline,"Mixed-frame cleanup balances");
}
fn void run()
{
    shaping(); failures(); frames();
    io::printn("Native font run V140 checks passed: shared multi-file/feature shaping, UTF16 ranges, raster/cache/geometry, partial failure cleanup, source pins and committed Frame rollback");
}
