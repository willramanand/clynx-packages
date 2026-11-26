module native_feature_checks;
import text @public, text::backend @public, platform::windows::dwrite @public, platform::windows::dwrite::slots @public, font_fixture, gpui, ui, ui::elements @public, std::math, std::io, libc;
alias dw=module platform::windows::dwrite;
alias slots=module platform::windows::dwrite::slots;
alias el=module ui::elements;
fn void check(bool value,String message)
{ if (!value) { io::eprintfn("NATIVE FONT FEATURE V139 CHECK FAILED: %s",message); libc::exit(1); } }
macro bool @fault_is(#expression,fault expected)
{ if (catch err=#expression) return err == expected; return false; }
fn text::FontFeatures options(bool disable=true,bool stylistic=false)
{
    text::FontFeature[2] entries; uint count=0;
    if (disable) entries[count++]=text::feature("calt",0)!!;
    if (stylistic) entries[count++]=text::feature("ss01",1)!!;
    return text::font_features(entries[:count])!!;
}
fn ulong coverage_sum(text::Atlas* atlas,text::Run run,bool weighted=false)
{
    ulong total=0;
    for (uint y=0;y<run.pixel_height;y++)
    {
        for (uint x=0;x<run.pixel_width;x++) total+=(ulong)atlas.pixels[(run.y+y)*text::WIDTH+run.x+x]*(weighted ? (ulong)x+1 : 1UL);
    }
    return total;
}
fn void shaping()
{
    uint baseline=dw::live_objects;
    text::FontRegistry registry; registry.init()!!;
    text::FontFile file=text::font_bytes(&registry,font_fixture::FEATURES[..])!!;
    text::Font normal=file.select("GPUI-C3-FeatureFont")!!;
    text::Font disabled=normal.with_features(options())!!;
    text::Font stylistic=normal.with_features(options(true,true))!!;
    text::Font both=normal.with_features(options(false,true))!!;
    text::Atlas* atlas=mem::new(text::Atlas); defer mem::free(atlas); atlas.reset()!!;
    text::Run a=atlas.prepare("AB",20,normal)!!;
    text::Run b=atlas.prepare("AB",20,disabled)!!;
    text::Run c=atlas.prepare("AB",20,stylistic)!!;
    text::Run d=atlas.prepare("AB",20,both)!!;
    io::printfn("Original GSUB advances: default %.3f, calt-off %.3f, ss01/calt-off %.3f, both %.3f",a.width,b.width,c.width,d.width);
    check(math::abs(a.width-30)<0.01 && math::abs(b.width-24)<0.01 && math::abs(c.width-30)<0.01 && math::abs(d.width-36)<0.01,"Actual GSUB substitutions change advances under selected features");
    check(atlas.count == 4 && atlas.string_count == 2 && a.x != b.x && b.x != c.x,"Feature-specific atlas runs share text bytes but never alias shaped pixels");
    check(coverage_sum(atlas,b)>0 && coverage_sum(atlas,a)>coverage_sum(atlas,b) && coverage_sum(atlas,d)>coverage_sum(atlas,a),"Original wider outlines produce independently observable raster coverage changes");
    check(coverage_sum(atlas,a,true) != coverage_sum(atlas,c,true),"Equal-advance feature choices still rasterize different glyph placement");
    check(atlas.prepare("AB",20,disabled)!!.x == b.x && atlas.count == 4,"Exact feature duplicate reuses cached pixels");
    check(math::abs(atlas.caret("AB",20,1,normal)!!.x-18)<0.01 && math::abs(atlas.caret("AB",20,1,disabled)!!.x-12)<0.01,"Caret uses same feature-selected shaping");
    check(atlas.hit_text("AB",20,8,10,normal)!!.offset == 0 && atlas.hit_text("AB",20,8,10,disabled)!!.offset == 1,"Hit testing follows changed advance boundaries");
    text::Regions ranges=atlas.selection_regions("AB",20,0,1,disabled)!!;
    check(ranges.count == 1 && math::abs(ranges.storage[0].width-12)<0.01,"Selection uses selected feature geometry");
    dw::Layout layout; ushort[2] value={'A','B'};
    check(layout.open_font(value[..],20,stylistic),"Actual private typography opens");
    dw::Object* typography; dw::TextRange range;
    int status=((dw::GetTypography)layout.layout.table[slots::IDWRITETEXTLAYOUT_GETTYPOGRAPHY])(layout.layout,0,&typography,&range);
    check(dw::acquired(status,typography) && range.start == 0 && range.length>=2,"Layout getter confirms typography applies to whole UTF16 source");
    uint count=((dw::FeatureCount)typography.table[slots::IDWRITETYPOGRAPHY_GETFONTFEATURECOUNT])(typography);
    check(count == 4,"One custom feature plus pinned three defaults reaches actual COM object");
    dw::Feature feature;
    check(((dw::GetFeature)typography.table[slots::IDWRITETYPOGRAPHY_GETFONTFEATURE])(typography,3,&feature)>=0 && feature.tag == 0x746c6163 && !feature.value,"Final native calt default honors explicit zero");
    dw::release(&typography); layout.close();
    file.release()!!; registry.close()!!;
    check(dw::live_objects == baseline,"Typography/layout/collection/font pins retire after real native geometry work");
}
struct FakeState
{
    dw::Object typography;
    dw::Feature[20] features;
    uint count,adds,creates,releases,refs,fail_add;
    bool fail_create,nonnull_error,fail_set;
    dw::TextRange range;
}
FakeState fake;
fn int fake_create(dw::Object* factory,dw::Object** output)
{
    fake.creates++;
    if (fake.fail_create && !fake.nonnull_error) { *output=null; return -2147467259; }
    *output=&fake.typography; fake.refs++;
    return fake.fail_create ? -2147467259 : 0;
}
fn int fake_add(dw::Object* typography,dw::Feature feature)
{
    fake.adds++;
    if (fake.fail_add == fake.adds) return -2147467259;
    fake.features[fake.count++]=feature; return 0;
}
fn int fake_set(dw::Object* layout,dw::Object* typography,dw::TextRange range)
{ fake.range=range; return fake.fail_set ? -2147467259 : 0; }
fn uint fake_release(dw::Object* typography)
{ check(fake.refs>0,"Fake reference balanced"); fake.refs--; fake.releases++; return fake.refs; }
fn void fault_cleanup()
{
    uint baseline=dw::live_objects;
    void*[64] factory_table; factory_table[slots::IDWRITEFACTORY_CREATETYPOGRAPHY]=(void*)&fake_create;
    void*[100] layout_table; layout_table[slots::IDWRITETEXTLAYOUT_SETTYPOGRAPHY]=(void*)&fake_set;
    void*[6] typography_table; typography_table[2]=(void*)&fake_release; typography_table[slots::IDWRITETYPOGRAPHY_ADDFONTFEATURE]=(void*)&fake_add;
    dw::Object factory={&factory_table[0]}; dw::Object layout={&layout_table[0]};
    text::FontFeature[5] entries={text::feature("ss01",7)!!,text::feature("calt",0)!!,text::feature("calt",3)!!,text::feature("liga",0)!!,text::feature("ZZZZ",uint::max)!!};
    text::FontFeatures features=text::font_features(entries[..])!!;
    for (uint scenario=0;scenario<10;scenario++)
    {
        fake={}; fake.typography.table=&typography_table[0];
        if (scenario == 1 || scenario == 2) { fake.fail_create=true; fake.nonnull_error=scenario == 2; }
        if (scenario>=3 && scenario<=8) fake.fail_add=scenario-2;
        if (scenario == 9) fake.fail_set=true;
        dw::Object* typography;
        bool success=dw::apply_features(&factory,&layout,features,123,&typography);
        check(success == (scenario == 0),"Real private adapter propagates every injected create/add/set failure");
        if (!scenario)
        {
            check(fake.count == 6 && fake.features[0].value == 7 && fake.features[1].value == 3 && fake.features[2].value == uint::max,"Arbitrary/duplicate nonzero pairs retain order and full u32");
            check(fake.features[3].tag == 0x6167696c && !fake.features[3].value && fake.features[4].tag == 0x67696c63 && fake.features[4].value == 1 && fake.features[5].tag == 0x746c6163 && !fake.features[5].value,"Pinned defaults append after explicit zero overrides");
            check(fake.range.start == 0 && fake.range.length == 123,"Private by-value range spans caller UTF16 length");
        }
        dw::release(&typography);
        check(!fake.refs && dw::live_objects == baseline && fake.releases == (scenario == 1 ? 0 : 1),"Partial nonnull output and every failed phase release acquired typography");
    }
    fake={}; fake.typography.table=&typography_table[0]; features.count=17; dw::Object* typography;
    check(!dw::apply_features(&factory,&layout,features,1,&typography) && !fake.creates && !typography,"Bad feature payload rejects before native create");
    fake={}; fake.typography.table=&typography_table[0]; text::FontFeature[16] maximum;
    foreach (i,&entry : maximum) *entry=text::feature("ss01",(uint)i)!!;
    check(dw::apply_features(&factory,&layout,text::font_features(maximum[..])!!,2,&typography) && fake.count == 19,"Inclusive feature limit admits sixteen copied pairs plus three defaults");
    dw::release(&typography); check(dw::live_objects == baseline && !fake.refs,"Inclusive feature capacity cleanup balances");
}
fn void? draw(el::Tree* tree,text::Font font)
{
    tree.@frame({10,20,100,40},el::box((el::Key)1,0).column(0,0);el::Frame frame)
    {
        (void)frame.add(frame.root()!,el::box((el::Key)2,40).inset(4).text_field((ui::Action)1,"AB",20,{1,1},ui::rgb(0xffffff)).font(font))!;
        font.features.entries[0].value=1;
        frame.finish()!;
    }!;
}
fn void frame_geometry()
{
    uint baseline=dw::live_objects;
    text::FontRegistry registry; registry.init()!!;
    text::FontFile file=text::font_bytes(&registry,font_fixture::FEATURES[..])!!;
    text::Font font=file.select("GPUI-C3-FeatureFont")!!.with_features(options())!!;
    gpui::App app; app.init()!!; el::Tree tree; tree.init(&app)!!;
    draw(&tree,font)!!; el::Key[2] path={(el::Key)1,(el::Key)2}; el::ElementId id=tree.find(path[..])!!;
    ui::Rect caret=tree.text_caret(id)!!;
    check(math::abs(caret.x-25.5f)<0.01 && tree.text_hit(id,22,caret.y+caret.height/2)!!.offset == 1,"Committed editor uses copied calt-off geometry after caller feature mutation");
    text::Font bad=font; bad.features.count=17;
    check(@fault_is(draw(&tree,bad),text::INVALID_TEXT) && tree.find(path[..])!!.equals(id) && tree.text_caret(id)!!.x == caret.x,"Malformed feature frame preserves committed identity/caret");
    tree.close()!!; app.close()!!; file.release()!!; registry.close()!!;
    check(dw::live_objects == baseline,"Feature field/native geometry cleanup balances");
}
fn void run()
{
    shaping(); fault_cleanup(); frame_geometry();
    io::printn("Native font feature V139 checks passed: actual original-font GSUB advances, feature atlas identity, typography metadata and matching caret/hit/selection");
}
