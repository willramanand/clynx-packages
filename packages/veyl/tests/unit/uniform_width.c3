module uniform_width_checks;
import gpui, ui, input, image, platform, std::math, std::io, libc;
import ui::elements @public;
alias el=module ui::elements;
const WIDE=(el::UniformListOptions){.horizontal=el::UniformWidth.UNCONSTRAINED};
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("UNIFORM WIDTH CHECK FAILED: %s",message); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch err=#expression) return err == expected;
    return false;
}
fn void? draw(el::Tree* tree, el::ScrollHandle handle, el::UniformListOptions options=WIDE, uint blocks=4,
    uint count=1000000, bool commit=true)
{
    uint samples=0;
    tree.@frame({10,20,50,34},el::box((el::Key)1,0).column(0,0); el::Frame source)
    {
        el::Node list=source.measured_uniform_list(source.root()!,el::box((el::Key)2,34).inset(2),{count,2,1,false},handle,options)!;
        source.layout()!;
        source.@measured_uniform_rows(list; el::Frame frame, uint index, el::Node row)
        {
            if (frame.tree != tree) samples++;
            el::Node wrap=frame.add(row,el::box((el::Key)7,0).height(el::content()).width(el::percent(1)).row(0,2).wrap(3))!;
            for (uint i=0;i<blocks;i++)
            {
                (void)frame.add(wrap,el::box((el::Key)(10+i),10).width(el::px(20)).bg(ui::rgb(0x123456)).on_click((ui::Action)(index*10+i+1)))!;
            }
        }!;
        check(samples == (count ? 1 : 0),"Natural width uses one shared sample build, not a callback per omitted row or per measurement pass");
        source.prepaint()!; source.paint()!; if (commit) source.commit()!;
    }!;
}
fn void measured_and_queries(gpui::App* app)
{
    el::ScrollRegistry registry; registry.init(app)!!; el::ScrollHandle handle=registry.create()!!;
    el::Tree tree; tree.init(app)!!; draw(&tree,handle)!!;
    el::UniformListInfo info=handle.uniform_info()!!;
    check(info.measurement.width == 86 && info.measurement.height == 10 && info.content_width == 86 &&
        info.options.horizontal == el::UniformWidth.UNCONSTRAINED && handle.info()!!.horizontal && handle.max_offset()!!.x == 40,
        "Natural width includes percentage row intrinsic children/gaps and selects one-line height before enabling horizontal overflow");
    check(handle.child_bounds(0)!!.width == 86 && handle.child_bounds(0)!!.x == 12 && handle.bounds()!!.width == 46,
        "Logical row bounds expose full content width while viewport stays padded and fixed");
    el::Key[5] last={(el::Key)1,(el::Key)2,(el::Key)1,(el::Key)7,(el::Key)13};
    el::ElementId target=tree.find(last[..])!!; handle.reveal(target,{.x=el::RevealAlign.END})!!;
    draw(&tree,handle)!!;
    check(handle.offset()!!.x == 40 && tree.hit(50,25)!!.id.equals(target),"Keyed reveal reaches a retained offscreen end-slot through horizontal candidate translation");
    handle.set_offset({25,5})!!; draw(&tree,handle)!!;
    check(handle.offset()!!.x == 25 && handle.offset()!!.y == 5 && handle.child_bounds(500000)!!.x == -13 && handle.child_bounds(500000)!!.width == 86 &&
        handle.logical_scroll_left()!!.offset == -25 && handle.logical_scroll_right()!!.offset == 15,
        "Queued diagonal offset and analytical horizontal anchors use full logical row width and translated origin");
    el::ScrollAnchor trailing=handle.logical_scroll_right()!!;
    handle.restore_anchor(trailing,el::ScrollAxis.HORIZONTAL,el::ScrollEdge.END)!!;
    draw(&tree,handle,WIDE,6,1000000,false)!!;
    check(handle.info()!!.pending && handle.uniform_info()!!.content_width == 86 && handle.offset()!!.x == 25,"Aborted width change preserves metadata, offset and queued anchor");
    draw(&tree,handle,WIDE,6)!!;
    check(handle.uniform_info()!!.content_width == 130 && handle.offset()!!.x == 69 && handle.offset()!!.y == 5 && handle.logical_scroll_right()!!.offset == 15,
        "Trailing horizontal anchor follows measured width change and preserves orthogonal vertical position");
    draw(&tree,handle,{},6,1000000,false)!!;
    check(handle.info()!!.horizontal && handle.offset()!!.x == 69,"Aborted fit-list mode change retains horizontal ownership");
    draw(&tree,handle,{},6)!!;
    check(!handle.info()!!.horizontal && !handle.offset()!!.x && handle.uniform_info()!!.content_width == 46 && handle.uniform_info()!!.measurement.height == 36,
        "Fit-list disables/clamps horizontal state and remeasures wrapped rows at viewport width");
    draw(&tree,handle,{.horizontal=el::UniformWidth.UNCONSTRAINED,.content_width=160})!!;
    check(handle.uniform_info()!!.measurement.width == 86 && handle.uniform_info()!!.content_width == 160 && handle.max_offset()!!.x == 114,
        "Explicit content minimum can widen measured rows without rewriting their natural measurement");
    draw(&tree,handle,{.horizontal=el::UniformWidth.UNCONSTRAINED,.content_width=160},4,0)!!;
    check(!handle.max_offset()!!.x && !handle.children_count()!! && handle.uniform_info()!!.content_width == 46,"Empty model contributes no natural or explicit horizontal overflow");
    tree.close()!!; handle.release()!!; registry.close()!!;
}
fn void fixed_and_input(gpui::App* app)
{
    el::ScrollRegistry registry; registry.init(app)!!; el::ScrollHandle handle=registry.create()!!;
    el::Tree tree; tree.init(app)!!; handle.set_offset({140,0})!!;
    tree.@frame({10,20,60,40},el::box((el::Key)1,0).column(0,0); el::Frame frame)
    {
        el::Node list=frame.uniform_list(frame.root()!!,el::box((el::Key)2,40),{1000000,20,0,false},handle,
            {.horizontal=el::UniformWidth.UNCONSTRAINED,.content_width=200})!!;
        frame.layout()!!;
        frame.@uniform_rows(list; uint index, el::Node row)
        {
            (void)frame.add(row,el::box((el::Key)7,20).width(el::px(20)).absolute().right(el::px(0)).bg(ui::rgb(0x336699)).on_click((ui::Action)(index+1)))!!;
        }!!;
        frame.prepaint()!!; frame.paint()!!; frame.commit()!!;
    }!!;
    check(handle.max_offset()!!.x == 140 && handle.offset()!!.x == 140 && tree.hit(60,25)!!.action == (ui::Action)1 && handle.child_bounds(0)!!.width == 200,
        "Explicit-height rows use supplied width for absolute end alignment, paint, hit and range");
    el::ScrollResult2D moved=tree.scroll_by(60,25,{10,15})!!;
    check(!moved.consumed.x && moved.remaining.x == 10 && moved.consumed.y == 15 && @fault_is(handle.child_bounds(0),el::STALE_LAYOUT),
        "Saturated horizontal axis passes residual while virtual vertical axis moves and invalidates geometry");
    draw(&tree,handle)!!;
    check(handle.offset()!!.x == 40 && handle.offset()!!.y == 15,"Fresh measured width clamps horizontal input state without resetting vertical offset");
    handle.reveal_item(500000,{.x=el::RevealAlign.END,.y=el::RevealAlign.START})!!; draw(&tree,handle)!!;
    check(handle.offset()!!.x == 40 && handle.offset()!!.y == 5000000,"Full-model item alignment resolves both enabled axes");
    handle.scroll_to_item(500000)!!; draw(&tree,handle)!!;
    check(!handle.offset()!!.x && handle.offset()!!.y == 5000000,"Nearest oversized row follows existing physical-start reveal policy on horizontal axis");
    (void)tree.dispatch({.kind=input::Kind.WHEEL_HORIZONTAL,.x=20,.y=25,.delta=0.25})!!;
    check(@fault_is(handle.uniform_info(),el::STALE_LAYOUT),"Horizontal wheel event invalidates virtual geometry until reconstruction");
    draw(&tree,handle)!!;
    check(handle.offset()!!.x == 12 && handle.offset()!!.y == 5000000 && tree.hit(26,25)!!.action == (ui::Action)5000002,
        "Horizontal wheel transport drives wide virtual row layout and hit targets without changing vertical position");
    tree.close()!!; handle.release()!!; registry.close()!!;
}
fn void? nested_frame(el::Tree* tree, el::ScrollHandle outer, el::ScrollHandle inner, el::UniformListOptions options=WIDE)
{
    tree.@frame({0,0,60,40},el::box((el::Key)1,0).column(0,0).align(el::Align.START).scroll_xy().track_scroll(outer); el::Frame source)
    {
        el::Node list=source.measured_uniform_list(source.root()!,el::box((el::Key)2,40).width(el::px(80)),{2,0,0,false},inner,options)!;
        (void)source.add(source.root()!,el::box((el::Key)9,60).width(el::px(100)))!;
        source.layout()!;
        source.@measured_uniform_rows(list; el::Frame frame, uint index, el::Node row)
        {
            el::Node wrap=frame.add(row,el::box((el::Key)7,0).height(el::content()).width(el::percent(1)).row(0,2).wrap(3))!;
            for (uint i=0;i<6;i++)
            {
                (void)frame.add(wrap,el::box((el::Key)(10+i),10).width(el::px(20)).on_click((ui::Action)(index*10+i+1)).bg(ui::rgb(0x225588)))!;
            }
        }!;
        source.prepaint()!; source.paint()!; source.commit()!;
    }!;
}
fn void nested_input(gpui::App* app)
{
    el::ScrollRegistry registry; registry.init(app)!!; el::ScrollHandle outer=registry.create()!!; el::ScrollHandle inner=registry.create()!!;
    el::Tree tree; tree.init(app)!!; inner.set_offset({45,0})!!; outer.set_offset({10,0})!!;
    nested_frame(&tree,outer,inner)!!;
    check(inner.max_offset()!!.x == 50 && outer.max_offset()!!.x == 40 && tree.hit(20,5)!!.action == (ui::Action)4,
        "Wide virtual rows share cumulative inner/outer translation and clipping");
    el::Key[5] path={(el::Key)1,(el::Key)2,(el::Key)2,(el::Key)7,(el::Key)15};
    el::ElementId target=tree.find(path[..])!!;
    check(tree.reveal(target,{.x=el::RevealAlign.END})!! == 2,"Nested keyed reveal queues both tracked ancestors of wide row content");
    nested_frame(&tree,outer,inner)!!;
    check(inner.offset()!!.x == 50 && outer.offset()!!.x == 20 && tree.hit(50,15)!!.id.equals(target),
        "Inner horizontal reveal settles before outer keyed projection and keeps the end slot visible");
    inner.set_offset({45,0})!!; outer.set_offset({10,0})!!; nested_frame(&tree,outer,inner)!!;
    el::ScrollResult2D moved=tree.scroll_by(5,5,{20,15})!!;
    check(moved.consumed.x == 20 && moved.consumed.y == 15 && !moved.remaining.x && !moved.remaining.y,
        "Horizontal virtual saturation and vertical model saturation pass independent diagonal residuals to ancestor");
    nested_frame(&tree,outer,inner)!!;
    check(inner.offset()!!.x == 50 && outer.offset()!!.x == 25 && outer.offset()!!.y == 15 && inner.child_bounds(1)!!.x == -75 &&
        inner.child_bounds(1)!!.y == -5 && tree.hit(20,2)!!.action == (ui::Action)15,
        "Rebuild publishes cumulative two-axis geometry for virtual queries and hits");
    nested_frame(&tree,outer,inner,{})!!;
    check(!inner.info()!!.horizontal && !inner.offset()!!.x && outer.offset()!!.x == 25,"Fit-list disables only its own horizontal state in nested chain");
    moved=tree.scroll_by(5,5,{15,0})!!;
    check(moved.consumed.x == 15 && !moved.remaining.x,"Disabled virtual axis passes full horizontal input to ancestor");
    nested_frame(&tree,outer,inner,{})!!;
    tree.close()!!; outer.release()!!; inner.release()!!; registry.close()!!;
}
fn void guards(gpui::App* app)
{
    el::ScrollRegistry registry; registry.init(app)!!; el::ScrollHandle handle=registry.create()!!;
    el::Tree tree; tree.init(app)!!; draw(&tree,handle)!!; handle.set_offset({25,5})!!;
    el::UniformWidth bad; *((uint*)&bad)=99;
    float infinity=math::FLOAT_MAX; infinity*=2;
    check(@fault_is(draw(&tree,handle,{.horizontal=bad}),el::INVALID_ELEMENT) &&
        @fault_is(draw(&tree,handle,{.horizontal=el::UniformWidth.UNCONSTRAINED,.content_width=-1}),el::INVALID_ELEMENT) &&
        @fault_is(draw(&tree,handle,{.horizontal=el::UniformWidth.UNCONSTRAINED,.content_width=infinity}),el::INVALID_ELEMENT) &&
        @fault_is(draw(&tree,handle,{.content_width=20}),el::INVALID_ELEMENT),
        "Forged mode, negative/nonfinite minimum and contradictory fit-list minimum reject at admission");
    check(@fault_is(draw(&tree,handle,{.horizontal=el::UniformWidth.UNCONSTRAINED,.content_width=1e30}),el::INVALID_ELEMENT) &&
        handle.info()!!.pending && handle.uniform_info()!!.content_width == 86 && !handle.offset()!!.x,
        "Finite extreme horizontal precision failure preserves committed geometry and pending diagonal request");
    draw(&tree,handle)!!; check(handle.offset()!!.x == 25 && handle.offset()!!.y == 5 && !handle.info()!!.pending,"Valid retry consumes preserved request");
    tree.close()!!; handle.release()!!; registry.close()!!;
}
fn void native_text(gpui::App* app)
{
    if (!platform::capabilities().shaped_text) return;
    el::ScrollRegistry registry; registry.init(app)!!; el::ScrollHandle handle=registry.create()!!;
    el::Tree tree; tree.init(app)!!;
    tree.@frame({0,0,40,60},el::box((el::Key)1,0).column(0,0); el::Frame source)
    {
        el::Node list=source.measured_uniform_list(source.root()!!,el::box((el::Key)2,60),{2,0,0,false},handle,WIDE)!!;
        source.layout()!!;
        source.@measured_uniform_rows(list; el::Frame frame, uint index, el::Node row)
        {
            (void)frame.add(row,el::box((el::Key)7,0).height(el::content()).shaped_label("A wide measured DirectWrite row",16,ui::rgb(0xffffff)).on_click((ui::Action)(index+1)))!!;
        }!!;
        source.prepaint()!!; source.paint()!!; source.commit()!!;
    }!!;
    check(handle.uniform_info()!!.measurement.width > 40 && handle.uniform_info()!!.content_width == handle.uniform_info()!!.measurement.width &&
        handle.max_offset()!!.x > 0 && tree.state.scene.atlas.count == 1 && tree.quads()!!.len > 0,
        "Native DirectWrite intrinsic width supplies wide row geometry and horizontal range with actual frame text pixels");
    tree.close()!!; handle.release()!!; registry.close()!!;
}
fn void intrinsic_image(gpui::App* app)
{
    image::Registry images; images.init()!!; char[3200] pixels; foreach (&byte : pixels) *byte=255;
    image::Owner picture=image::rgba(&images,80,10,pixels[..])!!;
    el::ScrollRegistry registry; registry.init(app)!!; el::ScrollHandle handle=registry.create()!!;
    el::Tree tree; tree.init(app)!!;
    for (uint pass=0;pass<2;pass++)
    {
        tree.@frame({10,20,120,40},el::box((el::Key)1,0).column(0,0).align(el::Align.START); el::Frame source)
        {
            el::Element description=el::box((el::Key)2,40).width(pass ? el::px(120) : el::content()).inset(2);
            el::Node list=source.measured_uniform_list(source.root()!!,description,{1,0,0,false},handle,{.horizontal=el::UniformWidth.UNCONSTRAINED,.sizing=el::UniformSizing.INFER})!!;
            source.layout()!!;
            source.@measured_uniform_rows(list; el::Frame frame, uint index, el::Node row)
            {
                (void)index;
                (void)frame.add(row,el::box((el::Key)7,0).height(el::content()).inset(2).picture(picture).on_click((ui::Action)1))!!;
            }!!;
            check(source.bounds(list)!!.width == (pass ? 120 : 88),"Natural measured width participates in content sizing and respects an explicit wider viewport");
            source.prepaint()!!; source.paint()!!; source.commit()!!;
        }!!;
        check(handle.uniform_info()!!.measurement.width == 84 && handle.uniform_info()!!.measurement.height == 14 &&
            handle.uniform_info()!!.content_width == (pass ? 116 : 84) && !handle.max_offset()!!.x && tree.state.scene.images.count == 1,
            "Image dimensions plus padding determine natural row size while actual rows fill at least viewport width");
        bool painted=false; foreach (quad : tree.quads()!!) if (quad.image_mode == 1 && quad.width == 80 && quad.height == 10) painted=true;
        check(painted && tree.hit(20,25)!!.action == (ui::Action)1,"Natural image width flows through actual atlas, paint and hit geometry");
    }
    tree.close()!!; handle.release()!!; registry.close()!!; picture.release()!!; images.close()!!;
}
fn void zero_percent(gpui::App* app)
{
    el::ScrollRegistry registry; registry.init(app)!!; el::ScrollHandle handle=registry.create()!!;
    el::Tree tree; tree.init(app)!!;
    tree.@frame({0,0,60,40},el::box((el::Key)1,0).column(0,0); el::Frame source)
    {
        el::Node list=source.measured_uniform_list(source.root()!!,el::box((el::Key)2,40),{1,0,0,false},handle,WIDE)!!;
        source.layout()!!;
        source.@measured_uniform_rows(list; el::Frame frame, uint index, el::Node row)
        {
            (void)index;
            (void)frame.add(row,el::box((el::Key)7,10).width(el::percent(0)).label("A deliberately zero-width child",1,ui::rgb(0xffffff)).clip())!!;
        }!!;
        source.prepaint()!!; source.paint()!!; source.commit()!!;
    }!!;
    check(handle.uniform_info()!!.measurement.width == 0 && handle.uniform_info()!!.content_width == 60 && !handle.max_offset()!!.x,
        "Definite zero-percent child remains zero in natural width pass instead of creating phantom overflow");
    tree.close()!!; handle.release()!!; registry.close()!!;
}
fn void run()
{
    gpui::App app; app.init()!!; measured_and_queries(&app); fixed_and_input(&app); nested_input(&app); guards(&app); native_text(&app); intrinsic_image(&app); zero_percent(&app); app.close()!!;
    io::printn("Uniform width V106 checks passed: fit/natural/explicit widths, percentage intrinsic sample, horizontal layout/scroll/reveal/anchors, diagonal input and transactional mode changes");
}
