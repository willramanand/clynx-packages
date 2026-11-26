module layout_style_checks;
import gpui, ui, ui::elements, std::math, std::io, libc;
import ui::layout @public;
alias ly=module ui::layout;
alias el=module ui::elements;
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("LAYOUT STYLE CHECK FAILED: %s",message); libc::exit(1); }
}
fn void near(float actual, float expected, String message) { check(math::abs(actual-expected) < 0.0001f,message); }
macro bool @fault_is(#expression, fault expected)
{
    if (catch err=#expression) return err == expected;
    return false;
}
fn void run()
{
    el::Element element=el::box((el::Key)1,20).width(el::percent(0.5f).between(10,120)).row_reverse(3,7).wrap_reverse(5)
        .align(el::Align.FLEX_END).align_self(el::Align.END).align_content(el::LineAlign.SPACE_EVENLY).justify(el::Justify.END)
        .grow(2).shrink(3).margin_left(el::margin_px(-2)).margin_right(el::margin_auto()).absolute()
        .left(el::px(-4)).bottom(el::percent(0.25f)).border(2,ui::rgb(0x334455)).clip();
    ly::Style style=element.layout_style({21,8})!!;
    check(style.width.kind == ly::DimensionKind.PERCENT && style.width.value == 0.5f && style.min_size.width.value == 10 && style.max_size.width.value == 120,"copied constrained percentage sizing");
    check(style.direction == ly::Direction.ROW_REVERSE && style.wrap == ly::WrapMode.WRAP_REVERSE && style.gap.width == 7 && style.gap.height == 5 && style.padding == 3,"direction/wrap and two-axis gaps map from Element");
    check(style.align_items == ly::Align.FLEX_END && style.align_self == ly::Align.END && style.align_content == ly::ContentAlign.SPACE_EVENLY && style.justify_content == ly::ContentAlign.FLEX_END,"physical/flex alignment and justification map explicitly");
    check(style.position == ly::Position.ABSOLUTE && style.inset.left.value == -4 && style.inset.bottom.kind == ly::DimensionKind.PERCENT && style.margin.left.value == -2 && style.margin.right.kind == ly::MarginKind.AUTO,"signed insets and auto margins map without clamping");
    check(style.intrinsic.width == 21 && style.intrinsic.height == 8 && style.grow == 2 && style.shrink == 3 && !style.border.left.value && style.overflow_x == ly::Overflow.CLIP,"intrinsic values copied; existing paint-only border and clip policy explicit");
    element=el::box((el::Key)2,10).column(2,9).wrap(4).scroll_xy();
    style=element.layout_style()!!;
    check(style.gap.width == 4 && style.gap.height == 9 && style.overflow_x == ly::Overflow.SCROLL && style.overflow_y == ly::Overflow.SCROLL,"column gaps transpose and scroll axes map independently");

    style={.width=ly::rem(2),.height=ly::percent(0.5f),.margin={.left=ly::margin_pixels(-1.5f)},.border={.left=ly::metric_pixels(0.1f)}};
    ly::Style device=ly::resolve_style(style,{1.25f,16,true})!!;
    near(device.width.value,40,"rem lengths resolve in logical space before scaling");
    check(device.height.kind == ly::DimensionKind.PERCENT && device.height.value == 0.5f,"percentages remain unsnapped ratios");
    near(device.margin.left.value,-2,"signed authored lengths round in device space");
    near(device.border.left.value,1,"nonzero stroke retains minimum one device pixel");
    float[8] ties={-2.5f,-1.5f,-0.5f,-0.49f,0.49f,0.5f,1.5f,2.5f};
    float[8] expected={-2,-1,0,0,0,0,1,2};
    foreach (index, value : ties) near(ly::half_toward_zero(value),expected[index],"nearest integer ties round toward zero");
    check(bitcast(ly::half_toward_zero(-0.5f),uint) == 0x80000000U,"negative midpoint preserves zero sign");
    ly::Size measured=ly::device_measurement({0.1f,1.01f},{1.5f,16,true})!!;
    near(measured.width,1,"measurement width rounds up in device space"); near(measured.height,2,"measurement height rounds up in device space");
    ly::LayoutOptions invalid_options={0,16,true};
    check(@fault_is(invalid_options.validate(),ly::INVALID_OPTIONS),"zero scale rejected");
    invalid_options={1,0,true}; check(@fault_is(invalid_options.validate(),ly::INVALID_OPTIONS),"zero rem size rejected");
    style={.border={.left=ly::metric_percent(0.1f)}};
    check(@fault_is(style.validate(),ly::INVALID_STYLE),"percentage borders rejected before packet conversion");
    style={.grid_column={ly::grid_line(0),{}}}; check(@fault_is(style.validate(),ly::INVALID_STYLE),"zero grid line rejected");
    style={.grid_row={ly::grid_span(65),{}}}; check(@fault_is(style.validate(),ly::INVALID_STYLE),"bounded grid span enforced");
    style={.display=ly::Display.GRID}; style.validate()!!;
    uint* enum_bits=(uint*)&style.wrap; *enum_bits=99;
    check(@fault_is(style.validate(),ly::INVALID_STYLE),"forged layout enum rejected in runtime validation");

    gpui::App* app=mem::new(gpui::App); defer mem::free(app); app.init()!!;
    ly::Registry registry; registry.init(app)!!; ly::Engine engine=registry.create()!!;
    ly::LayoutId root=engine.request({.width=ly::pixels(4.6f),.height=ly::pixels(3)})!!;
    engine.compute(root,ly::min_size())!!;
    near(engine.bounds(root)!!.width,5,"default production solve enables authored rounding");
    engine.compute(root,ly::min_size(),{1,16,false})!!;
    near(engine.bounds(root)!!.width,4.6f,"explicit raw comparison mode retains fractional authored width");
    engine.compute(root,ly::min_size(),{1.5f,16,true})!!;
    near(engine.bounds(root)!!.width,7.0f/1.5f,"scaled authored width returns logical snapped bounds");
    check(engine.style(root)!!.width.value == 4.6f,"device conversion never mutates authored model");
    ulong revision=engine.info()!!.revision;
    check(@fault_is(engine.compute(root,ly::min_size(),{bitcast(0x7fc00000U,float),16,true}),ly::INVALID_OPTIONS),"nonfinite options reject before solve");
    check(@fault_is(engine.compute(root,ly::min_size(),{math::FLOAT_MAX,16,true}),ly::INVALID_LAYOUT),"scaled arithmetic overflow rejects before backend");
    near(engine.bounds(root)!!.width,7.0f/1.5f,"failed options/overflow preserve previous geometry");
    check(engine.info()!!.revision == revision && !engine.info()!!.busy,"failed conversion preserves model and releases guard");
    engine.release()!!; registry.close()!!; app.close()!!;
    io::printn("Layout style V119 checks passed: Element mapping, rem/percent/signed metrics, stroke/measurement rounding, typed admission and option/overflow rollback");
}
