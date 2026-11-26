module native_styled_checks;
import text @public, text::backend @public, platform::windows::dwrite @public, platform::windows::dwrite::slots @public;
import font_fixture, styled_text_checks, gpui, ui, ui::elements @public, ownership, std::io, std::math, libc;
alias dw=module platform::windows::dwrite;
alias slots=module platform::windows::dwrite::slots;
alias el=module ui::elements;
fn void check(bool condition,String message)
{ if (!condition) { io::eprintfn("NATIVE STYLED V141 FAILED: %s",message); libc::exit(1); } }
macro bool @fault_is(#expression,fault expected)
{ if (catch err=#expression) return err == expected; return false; }
fn ulong ink(text::Atlas* atlas,text::Run run,uint start,uint end)
{
    ulong sum=0;
    for (uint y=0;y<run.pixel_height;y++) for (uint x=start;x<end && x<run.pixel_width;x++) sum+=atlas.pixels[(run.y+y)*text::WIDTH+run.x+x];
    return sum;
}
fn void actual()
{
    uint baseline=dw::live_objects; uint effect_baseline=dw::live_effects;
    text::FontRegistry registry; registry.init()!!;
    text::FontFile narrow=text::font_bytes(&registry,font_fixture::NARROW[..])!!;
    text::FontFile wide=text::font_bytes(&registry,font_fixture::WIDE[..])!!;
    text::TextRun[2] runs=styled_text_checks::styles(narrow.select("GPUI-C3-TestFont")!!);
    runs[1].font=wide.select("GPUI-C3-TestFont")!!;
    text::Atlas* atlas=mem::new(text::Atlas); defer mem::free(atlas); atlas.reset()!!;
    text::StyledLine line=atlas.prepare_styled("AB",20,runs[..])!!;
    check(line.count == 2 && line.rectangle_count == 3 && math::abs(line.width-30)<0.01,"Actual styled line has two colored masks, background, underline and strike");
    check(ink(atlas,line.layers[0].run,0,32)>0 && !ink(atlas,line.layers[0].run,15,32) && ink(atlas,line.layers[1].run,13,32)>0 && !ink(atlas,line.layers[1].run,0,12),"Actual IUnknown effects isolate A and B into their own full-layout glyph masks");
    check(line.layers[0].color.r == 1 && line.layers[1].color.g == 1 && math::abs(line.rectangles[0].bounds.width-12)<0.01 && math::abs(line.rectangles[1].bounds.x-12)<0.01 && math::abs(line.rectangles[1].bounds.width-18)<0.01,"Copied colors/background/decoration extents follow native span geometry");
    check(atlas.prepare_styled("AB",20,runs[..])!!.layers[0].run.x == line.layers[0].run.x && atlas.styled_count == 1,"Complete rich cache key reuses exact style");
    check(math::abs(atlas.measure_styled("AB",20,runs[..])!!.width-30)<0.01 && math::abs(atlas.caret_styled("AB",20,1,runs[..])!!.x-12)<0.01 && atlas.hit_styled("AB",20,8,10,runs[..])!!.offset == 1 && math::abs(atlas.selection_styled("AB",20,1,2,runs[..])!!.storage[0].width-18)<0.01,"Styled measure/caret/hit/selection share paint-boundary layout");
    // Background-only boundary is a paint rectangle boundary, not a glyph boundary.
    text::TextRun[2] backgrounds={{.length=1,.font=runs[0].font,.color=ui::rgb(0xffffff),.has_background=true,.background=ui::rgb(0xff0000)},
                                {.length=1,.font=runs[0].font,.color=ui::rgb(0xffffff),.has_background=true,.background=ui::rgb(0x0000ff)}};
    check(atlas.prepare_styled("AB",20,backgrounds[..])!!.count == 1,"Different backgrounds preserve one glyph group");
    text::TextRun[16] maximum;
    foreach (i,&entry : maximum) *entry={.length=1,.font=runs[i%2].font,.color=i%2 ? ui::rgb(0xff0000) : ui::rgb(0x00ff00)};
    text::StyledLine full=atlas.prepare_styled("ABABABABABABABAB",20,maximum[..])!!;
    check(full.count == 16 && math::abs(full.width-240)<0.01,"Inclusive sixteen paint groups retain ranged font geometry");
    foreach (layer : full.layers[:full.count]) check(ink(atlas,layer.run,0,layer.run.pixel_width)>0,"Every inclusive-capacity native glyph effect produces its own mask");
    check(atlas.measure_styled("",20,{})!!.width == 0 && atlas.caret_styled("",20,0,{})!!.x == 0,"Empty rich geometry remains a valid zero-advance line");
    text::backend::Layout layout;
    check(layout.open_styled("AB",20,text::text_runs("AB",runs[..])!!),"Actual rich layout opens with retained effect markers");
    dw::Layout* state=layout.state;
    check(state.effect_count == 2 && state.effects[0].refs>1 && state.effects[1].refs>1 && dw::live_effects == effect_baseline+2,"Native layout retains independent marker references");
    check(math::abs(line.rectangles[1].bounds.y-(state.baseline+(state.metrics.height-state.baseline)*0.618f))<0.01 && math::abs(line.rectangles[2].bounds.y-state.baseline*0.75f)<0.01,"Solid decoration positions follow pinned line baseline formulas");
    layout.close(); check(dw::live_effects == effect_baseline,"Actual markers retire with native layout");
    text::TextRun[3] unicode_runs={runs[0],runs[1],runs[0]};
    unicode_runs[1].length=4;
    check(layout.open_styled("A\U0001f600B",20,text::text_runs("A\U0001f600B",unicode_runs[..])!!),"Actual rich supplementary-scalar layout opens");
    state=layout.state; dw::Object* effect; dw::TextRange range;
    int status=((dw::GetTypography)state.layout.table[slots::IDWRITETEXTLAYOUT_GETDRAWINGEFFECT])(state.layout,3,&effect,&range);
    check(dw::acquired(status,effect) && effect == (dw::Object*)&state.effects[2] && range.start == 3 && range.length == 1,"Native marker getter verifies final paint group UTF16 range after supplementary scalar");
    dw::release(&effect); layout.close();
    text::TextRun[2] wavy_runs=runs;
    wavy_runs[1].underline.wavy=true;
    sz old_count=atlas.styled_count;
    text::StyledLine wavy=atlas.prepare_styled("AB",20,wavy_runs[..])!!;
    check(wavy.rectangles[1].wavy && wavy.rectangles[1].bounds.height == 3 && atlas.styled_count == old_count+1 && atlas.prepare_styled("AB",20,wavy_runs[..])!!.layers[0].run.x == wavy.layers[0].run.x,"Copied wavy flag participates in actual rich cache identity");
    ui::Scene* scene=mem::new(ui::Scene); defer mem::free(scene);
    scene.styled_run(wavy,12,16)!!;
    check(scene.count == 5 && scene.quads[3].image_mode == 6 && scene.quads[3].shape_y == 34 && scene.quads[3].shape_height == 3 && scene.quads[3].stroke == 1,"Actual native decoration geometry paints snapped analytic wave band");
    wavy_runs[0].underline=text::decoration(2,true)!!.tint(ui::rgb(0xffffff))!!;
    wavy_runs[1].underline=wavy_runs[0].underline;
    text::StyledLine continuous=atlas.prepare_styled("AB",20,wavy_runs[..])!!;
    uint waves=0;
    foreach (rectangle : continuous.rectangles[:continuous.rectangle_count])
    {
        if (!rectangle.wavy) continue;
        waves++; check(rectangle.bounds.x == 0 && math::abs(rectangle.bounds.width-30)<0.01,"Same explicit wavy color/style joins adjacent native font ranges");
    }
    check(waves == 1,"One continuous wave survives a mixed-font/foreground boundary");
    sz count=atlas.styled_count; sz strings=atlas.string_count; uint x=atlas.x; uint y=atlas.y;
    runs[1].font=text::font("GPUI-C3-MISSING-RICH-V141")!!;
    check(@fault_is(atlas.prepare_styled("AB",20,runs[..]),text::TEXT_FAILED) && atlas.styled_count == count && atlas.string_count == strings && atlas.x == x && atlas.y == y,"Actual late font failure leaves rich atlas metadata unchanged");
    runs[1].font=wide.select("GPUI-C3-TestFont")!!;
    wide.release()!!;
    check(@fault_is(atlas.prepare_styled("AB",20,runs[..]),ownership::STALE_HANDLE),"Retired source rejects exact cached rich pixels");
    narrow.release()!!; registry.close()!!;
    check(dw::live_objects == baseline && dw::live_effects == effect_baseline,"Actual styled geometry/raster/failure native references balance");
}
uint step,fail_step,marker_count;
dw::Effect*[3] markers;
fn int effect_set(dw::Object* layout,dw::Object* effect,dw::TextRange range)
{
    dw::Effect* marker=(dw::Effect*)effect;
    (void)dw::effect_add(marker); markers[marker_count++]=marker; step++;
    return step == fail_step ? -2147467259 : 0;
}
fn int size_set(dw::Object* layout,float size,dw::TextRange range)
{
    check(range.start == (step == 2 ? 1 : 2) && (range.start == 1 ? size>20 : size == 20),"Alternating next-up size preserves paint-boundary ligature policy");
    step++; return step == fail_step ? -2147467259 : 0;
}
fn uint fake_release(dw::Object* layout)
{ foreach (marker : markers[:marker_count]) (void)dw::effect_release(marker); return 0; }
fn int fake_metrics(dw::Object* layout,dw::Metrics* output)
{ step++; *output={.trailing_width=10,.height=20}; return step == fail_step ? -2147467259 : 0; }
fn int fake_lines(dw::Object* layout,dw::LineMetrics* output,uint capacity,uint* count)
{ step++; *output={.height=20,.baseline=16}; *count=1; return step == fail_step ? -2147467259 : 0; }
fn int fake_dimension(dw::Object* layout,float value)
{ step++; return step == fail_step ? -2147467259 : 0; }
fn int fake_overhang(dw::Object* layout,dw::Overhang* output)
{ step++; *output={}; return step == fail_step ? -2147467259 : 0; }
fn void failures()
{
    uint baseline=dw::live_objects; uint effect_baseline=dw::live_effects;
    void*[100] table; table[2]=(void*)&fake_release;
    table[slots::IDWRITETEXTLAYOUT_SETDRAWINGEFFECT]=(void*)&effect_set;
    table[slots::IDWRITETEXTLAYOUT_SETFONTSIZE]=(void*)&size_set;
    table[slots::IDWRITETEXTLAYOUT_GETMETRICS]=(void*)&fake_metrics;
    table[slots::IDWRITETEXTLAYOUT_GETLINEMETRICS]=(void*)&fake_lines;
    table[slots::IDWRITETEXTLAYOUT_SETMAXWIDTH]=(void*)&fake_dimension;
    table[slots::IDWRITETEXTLAYOUT_SETMAXHEIGHT]=(void*)&fake_dimension;
    table[slots::IDWRITETEXTLAYOUT_GETOVERHANGMETRICS]=(void*)&fake_overhang;
    dw::Object object={&table[0]}; uint[3] lengths={1,1,1};
    for (uint i=1;i<=10;i++)
    {
        dw::Layout layout; layout.layout=&object; check(dw::acquired(0,&object),"Fake native layout reference enters counter");
        step=0; fail_step=i; marker_count=0; markers={};
        check(!layout.set_effects(lengths[..],20) && step == i,"Every native drawing effect/size/metrics/dimension failure propagates");
        uint count=layout.effect_count; layout.close();
        foreach (effect : layout.effects[:count]) check(!effect.refs && !effect.active,"Partial native holds release before marker owner retirement");
        check(dw::live_objects == baseline && dw::live_effects == effect_baseline,"All partial marker/reference failures balance");
    }
    dw::Effect marker={&dw::effect_table,1,true}; dw::live_effects++;
    void* output;
    check(dw::effect_query(&marker,&dw::unknown_guid,&output) == 0 && output == &marker && marker.refs == 2,"Native marker implements only IUnknown lifetime");
    (void)dw::effect_release(&marker);
    check(dw::effect_query(&marker,&dw::renderer_guid,&output)<0 && !output && marker.refs == 1,"Unsupported marker interface rejects without retention");
    marker.close(); check(!marker.refs && dw::effect_query(&marker,&dw::unknown_guid,&output)<0 && !output,"Inactive marker rejects queries");
}
fn void? draw(el::Tree* tree,text::TextRun[] runs,bool mutate=false)
{
    tree.@frame({0,0,100,40},el::box((el::Key)1,0).column(0,0).align(el::Align.START);el::Frame frame)
    {
        (void)frame.add(frame.root()!,el::box((el::Key)2,0).height(el::content()).styled_label("AB",20,runs))!;
        if (mutate) { runs[0].color=ui::rgb(0xffffff); runs[1].underline.wavy=false; }
        frame.finish()!;
    }!;
}
fn void frames()
{
    uint baseline=dw::live_objects; uint effect_baseline=dw::live_effects;
    text::FontRegistry fonts; fonts.init()!!; text::FontFile file=text::font_bytes(&fonts,font_fixture::NARROW[..])!!;
    text::TextRun[2] runs=styled_text_checks::styles(file.select("GPUI-C3-TestFont")!!);
    runs[1].underline.wavy=true;
    gpui::App app; app.init()!!; el::Tree tree; tree.init(&app)!!; draw(&tree,runs[..],true)!!;
    check(tree.quads()!!.len == 5 && tree.quads()!![0].b == 1 && tree.quads()!![1].r == 1 && tree.quads()!![1].g == 0,"Production rich Frame keeps captured caller color and ordered background/glyph/decor quads");
    check(tree.quads()!![3].image_mode == 6,"Frame retains copied wavy flag after caller clears it");
    el::Key[2] path={(el::Key)1,(el::Key)2}; el::ElementId previous=tree.find(path[..])!!;
    runs[1].font=text::font("GPUI-C3-MISSING-RICH-V141")!!;
    check(@fault_is(draw(&tree,runs[..]),text::TEXT_FAILED) && tree.find(path[..])!!.equals(previous) && tree.quads()!!.len == 5,"Failed rich Frame retains committed scene/identity");
    tree.close()!!; app.close()!!; file.release()!!; fonts.close()!!;
    check(dw::live_objects == baseline && dw::live_effects == effect_baseline,"Rich Frame cleanup balances");
}
fn void run()
{
    actual(); failures(); frames();
    io::printn("Native styled V141 checks passed: actual isolated glyph masks, paint/geometry/baseline grouping, source retirement, all effect/size failures and captured Frame rollback");
}
