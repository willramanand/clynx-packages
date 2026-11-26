module scroll_xy_checks;
import gpui, ui, input, input::bindings, image, gpu, std::io, std::math, libc;
import ui::elements @public;
alias el = module ui::elements;
const ROOT=(el::Key)1;
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("TWO AXIS SCROLL CHECK FAILED: %s",message); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch err=#expression) return err == expected;
    return false;
}
fn el::ElementId root_id(el::Tree* tree) { el::Key[1] path={ROOT}; return tree.find(path[..])!!; }
fn el::ElementId child_id(el::Tree* tree, uint key) { el::Key[2] path={ROOT,(el::Key)key}; return tree.find(path[..])!!; }
fn void? horizontal(el::Tree* tree, uint count=6, bool reverse=false, bool commit=true, bool enabled=true)
{
    el::Element root=el::box(ROOT,0).row(0,0).reverse(reverse);
    root=enabled ? root.scroll_x() : root.scroll_y();
    tree.@frame({0,0,60,50},root; el::Frame frame)
    {
        for (uint i=0;i<count;i++) (void)frame.add(frame.root()!,el::box((el::Key)(i+2),40).width(el::px(20)).bg(ui::rgb(0x334455)).on_click((ui::Action)(i+1)))!;
        frame.layout()!; frame.prepaint()!; frame.paint()!; if (commit) frame.commit()!;
    }!;
}
fn void? horizontal_candidate(el::Tree* tree, uint count=2, bool enabled=true)
{
    horizontal(tree,count,false,false,enabled)!;
}
fn void horizontal_state(el::Tree* tree)
{
    horizontal(tree)!!; el::ElementId root=root_id(tree);
    check(tree.scroll_info_x(root)!!.limit == 60 && !tree.scroll_info_x(root)!!.offset && @fault_is(tree.scroll_info(root),el::NOT_SCROLLABLE), "Horizontal-only axis has independent queried range");
    el::ScrollResult vertical=tree.scroll(1,1,10)!!;
    check(!vertical.consumed && vertical.remaining == 10 && tree.hit(1,1)!!.action == (ui::Action)1, "Disabled vertical axis passes distance without invalidating horizontal geometry");
    el::ScrollResult moved=tree.scroll_horizontal(1,1,25)!!;
    check(moved.consumed == 25 && !moved.remaining && @fault_is(tree.hit(1,1),el::STALE_LAYOUT), "Horizontal movement consumes pixels and retires old geometry");
    horizontal(tree)!!;
    check(tree.scroll_info_x(root)!!.offset == 25 && tree.hit(1,1)!!.action == (ui::Action)2 && tree.hit(1,1)!!.bounds.width == 15, "Keyed horizontal offset shares exact clipped paint/hit bounds");
    el::ElementId second=child_id(tree,3); tree.focus(second)!!;
    (void)tree.key(input::Key.ENTER,true)!!;
    (void)tree.pointer({1,1,true,false,true,false})!!;
    (void)tree.scroll_horizontal(1,1,5)!!;
    check(!tree.pointer({1,1,false,true,false,false})!!, "Horizontal movement suppresses held pointer activation while layout is stale");
    horizontal(tree)!!; check(!tree.key(input::Key.ENTER,false)!!, "Horizontal movement cancels held key activation");
    horizontal_candidate(tree)!!;
    check(tree.scroll_info_x(root)!!.offset == 30 && tree.scroll_info_x(root)!!.limit == 60, "Aborted horizontal shrink cannot publish clamp");
    horizontal(tree,2)!!;
    check(!tree.scroll_info_x(root)!!.offset && !tree.scroll_info_x(root)!!.limit, "Committed shrink clamps horizontal range and offset");
    horizontal(tree)!!; (void)tree.scroll_horizontal(1,1,20)!!; horizontal(tree)!!;
    horizontal_candidate(tree,6,false)!!;
    check(tree.scroll_info_x(root)!!.offset == 20, "Aborted axis disable retains committed horizontal ownership");
    horizontal(tree,6,false,true,false)!!;
    check(@fault_is(tree.scroll_info_x(root),el::NOT_SCROLLABLE) && tree.hit(1,1)!!.action == (ui::Action)1, "Committed axis disable clears horizontal offset while preserving element path");
    horizontal(tree)!!;
    check(root_id(tree).equals(root) && !tree.scroll_info_x(root)!!.offset, "Re-enabling axis starts at its clamped zero offset");
    moved=tree.scroll_horizontal(1,1,1000)!!;
    check(moved.consumed == 60 && moved.remaining == 940, "Horizontal trailing clamp preserves residual"); horizontal(tree)!!;
    moved=tree.scroll_horizontal(1,1,-1000)!!;
    check(moved.consumed == -60 && moved.remaining == -940, "Horizontal return clamp preserves negative residual"); horizontal(tree)!!;
}
fn void reverse_ranges(el::Tree* tree)
{
    for (uint mode=0;mode<2;mode++)
    {
        el::Element root=mode ? el::box(ROOT,0).column(0,0).wrap_reverse() : el::box(ROOT,0).row_reverse(0,0);
        tree.@frame({0,0,60,50},root.scroll_x(); el::Frame frame)
        {
            for (uint i=0;i<6;i++) (void)frame.add(frame.root()!!,el::box((el::Key)(i+2),40).width(el::px(20)).bg(ui::rgb(0x334455)).on_click((ui::Action)(i+1)))!!;
            frame.finish()!!;
        }!!;
        check(tree.scroll_info_x(root_id(tree))!!.minimum == -60 && !tree.scroll_info_x(root_id(tree))!!.limit && tree.hit(1,1)!!.action == (ui::Action)3, "Reverse rows and reverse-wrapped columns expose signed leading horizontal extent");
        el::ScrollResult moved=tree.scroll_horizontal(1,1,-60)!!;
        check(moved.consumed == -60 && !moved.remaining, "Leading horizontal content is reachable with physical negative movement");
        // Reset to forward flow: candidate clamp must remove the negative offset.
        horizontal(tree)!!;
        check(!tree.scroll_info_x(root_id(tree))!!.offset && tree.hit(1,1)!!.action == (ui::Action)1, "Changing direction clamps signed horizontal offset transactionally");
    }
    tree.@frame({0,0,60,50},el::box(ROOT,0).row(0,0).scroll_x(); el::Frame frame)
    {
        (void)frame.add(frame.root()!!,el::box((el::Key)2,10).width(el::px(120)).margin_right(el::margin_px(10)))!!;
        frame.finish()!!;
    }!!;
    check(tree.scroll_info_x(root_id(tree))!!.limit == 70, "Horizontal range includes trailing physical margin");
}
fn void? plane(el::Tree* tree, float expected_x=0, float expected_y=0)
{
    tree.@frame({0,0,100,80},el::box(ROOT,0).column(0,0).scroll_xy(); el::Frame frame)
    {
        el::Node child=frame.add(frame.root()!,el::box((el::Key)2,140).width(el::px(160)).bg(ui::rgb(0x123456)).on_click((ui::Action)1))!;
        frame.layout()!;
        check(frame.bounds(child)!!.x == 0 && frame.bounds(child)!!.y == 0, "Layout exposes unscrolled plane geometry");
        frame.prepaint()!;
        check(frame.bounds(child)!!.x == -expected_x && frame.bounds(child)!!.y == -expected_y && frame.bounds(frame.root()!)!!.x == 0 && frame.bounds(frame.root()!)!!.y == 0, "Prepaint translates descendants in both axes while root remains stationary");
        frame.paint()!; frame.commit()!;
    }!;
}
fn void diagonal(el::Tree* tree)
{
    // Previous fixture was x-only with a possibly retained offset; same root
    // identity has offset zero here and both limits are recomputed.
    plane(tree)!!; el::ElementId root=root_id(tree);
    check(tree.scroll_info_x(root)!!.limit == 60 && tree.scroll_info(root)!!.limit == 60, "Two axes publish independent ranges");
    float infinity=math::FLOAT_MAX; infinity*=2;
    check(@fault_is(tree.scroll_by(1,1,{10,infinity}),el::INVALID_ELEMENT) && !tree.scroll_info_x(root)!!.offset && !tree.scroll_info(root)!!.offset, "Invalid second component rejects before either axis mutates");
    el::ScrollResult2D moved=tree.scroll_by(1,1,{20,30})!!;
    check(moved.consumed.x == 20 && moved.consumed.y == 30 && !moved.remaining.x && !moved.remaining.y, "One diagonal request completes both axes before marking geometry stale");
    check(@fault_is(tree.scroll_horizontal(1,1,1),el::STALE_LAYOUT), "Later scalar geometry input waits for a successful commit");
    plane(tree,20,30)!!;
    check(tree.hit(1,1)!!.bounds.width == 100 && tree.hit(1,1)!!.bounds.height == 80 && tree.quads()!![0].width == 100 && tree.quads()!![0].height == 80, "Translated plane hit and paint share viewport crop");
    moved=tree.scroll_by(1,1,{100,-100})!!;
    check(moved.consumed.x == 40 && moved.consumed.y == -30 && moved.remaining.x == 60 && moved.remaining.y == -70, "Opposite signed components clamp and preserve residuals independently");
    plane(tree,60,0)!!;
}
fn void? nested_frame(el::Tree* tree, uint mode=3)
{
    tree.@frame({0,0,100,80},el::box(ROOT,0).column(0,0).align(el::Align.START).scroll_xy(); el::Frame frame)
    {
        el::Element inner=el::box((el::Key)2,60).width(el::px(60)).column(0,0);
        if (mode & 1) inner=inner.scroll_x();
        if (mode & 2) inner=inner.scroll_y();
        el::Node group=frame.add(frame.root()!,inner)!;
        (void)frame.add(group,el::box((el::Key)3,100).width(el::px(100)).bg(ui::rgb(0x123456)))!;
        (void)frame.add(frame.root()!,el::box((el::Key)4,80).width(el::px(160)))!;
        frame.finish()!;
    }!;
}
fn void nested(gpui::App* app)
{
    for (uint mode=1;mode<=3;mode++)
    {
        el::Tree tree; tree.init(app)!!; nested_frame(&tree,mode)!!;
        el::ScrollResult2D moved=tree.scroll_by(5,5,{70,90})!!;
        check(moved.consumed.x == (mode == 2 ? 60 : 70) && moved.remaining.x == (mode == 2 ? 10 : 0) && moved.consumed.y == (mode == 1 ? 60 : 90) && moved.remaining.y == (mode == 1 ? 30 : 0), "Each axis skips disabled inner axes and bubbles its own residual to forward ancestor");
        el::ElementId inner=child_id(&tree,2);
        if (mode & 1) check(tree.scroll_info_x(inner)!!.offset == 40, "Inner x saturates independently");
        if (mode & 2) check(tree.scroll_info(inner)!!.offset == 40, "Inner y saturates independently");
        nested_frame(&tree,mode)!!;
        if (mode == 3)
        {
            moved=tree.scroll_by(5,5,{100,100})!!;
            check(moved.consumed.x == 30 && moved.consumed.y == 10 && moved.remaining.x == 70 && moved.remaining.y == 90, "Saturated inner passes both components to remaining outer bounds");
            nested_frame(&tree,mode)!!;
        }
        tree.close()!!;
    }
    el::Tree tree; tree.init(app)!!; nested_frame(&tree)!!;
    el::ElementId root=root_id(&tree); el::ElementId inner=child_id(&tree,2);
    el::ElementId saved=tree.state.scroll_regions[0].id; tree.state.scroll_regions[0].id.generation++;
    check(@fault_is(tree.scroll_by(5,5,{70,90}),el::STALE_ELEMENT) && !tree.scroll_info_x(inner)!!.offset && !tree.scroll_info(inner)!!.offset && !tree.scroll_info_x(root)!!.offset, "Staged inner offsets roll back if a later ancestor identity is invalid");
    tree.state.scroll_regions[0].id=saved;
    uint parent=tree.state.scroll_regions[1].parent; tree.state.scroll_regions[1].parent=2;
    check(@fault_is(tree.scroll_by(5,5,{10,10}),el::INVALID_ELEMENT), "Malformed parent cycle rejects before state publication");
    tree.state.scroll_regions[1].parent=parent; tree.close()!!;
}
fn void? visual_frame(el::Tree* tree, image::Owner source)
{
    tree.@frame({0,0,16,16},el::box(ROOT,0).row(0,0).scroll_xy(); el::Frame frame)
    {
        (void)frame.add(frame.root()!,el::box((el::Key)2,32).width(el::px(32)).bg(ui::rgb(0x123456)).rounded(4)
            .picture(source,el::ImageFit.STRETCH).label("XX",1,ui::rgb(0xffffff)).on_click((ui::Action)1))!;
        frame.finish()!;
    }!;
}
fn void visual(gpui::App* app)
{
    el::Tree tree; tree.init(app)!!; image::Registry registry; registry.init()!!;
    char[16] pixels={255,0,0,255,0,255,0,255,0,0,255,255,255,255,255,255};
    image::Owner source=image::rgba(&registry,2,2,pixels[..])!!;
    visual_frame(&tree,source)!!; el::ElementId child=child_id(&tree,2); tree.focus(child)!!;
    (void)tree.scroll_by(1,1,{8,4})!!; visual_frame(&tree,source)!!; source.release()!!;
    bool sprite=false; bool glyph=false; bool rounded=false;
    foreach (q : tree.quads()!!)
    {
        check(q.x >= 0 && q.y >= 0 && q.x+q.width <= 16 && q.y+q.height <= 16, "Two-axis image/glyph/rounded/focus output shares committed viewport clip");
        if (q.image_mode)
        {
            sprite=true;
            check(q.u == 0.5 && q.v == 0.25 && q.uw == 1 && q.vh == 1, "Two-axis image crop remaps both UV axes against original translated picture");
        }
        if (!q.image_mode && q.r == 1 && q.g == 1 && q.b == 1 && !q.radius) glyph=true;
        if (q.radius) { rounded=true; check(q.shape_x == -8 && q.shape_y == -4 && q.shape_width == 32 && q.shape_height == 32, "Rounded fills/focus retain original translated geometry under crop"); }
    }
    check(sprite && glyph && rounded && tree.focused()!!.equals(child) && tree.hit(1,1)!!.id.equals(child), "Images, glyphs, keyed focus and hits survive a diagonal scroll");
    gpu::validate_scene(tree.quads()!!,tree.text_pixels()!!,tree.image_pixels()!!)!!;
    tree.close()!!; registry.close()!!;
}
fn void quantization(gpui::App* app)
{
    el::Tree tree; tree.init(app)!!;
    for (uint pass=0;pass<2;pass++)
    {
        tree.@frame({0,0,16,16},el::box(ROOT,0).row(0,0).scroll_x(); el::Frame frame)
        {
            (void)frame.add(frame.root()!!,el::box((el::Key)2,16).width(el::px(100000000)).bg(ui::rgb(0x123456)))!!;
            frame.finish()!!;
        }!!;
        if (!pass) (void)tree.scroll_horizontal(1,1,16777216)!!;
    }
    float supplied=1.1;
    el::ScrollResult result=tree.scroll_horizontal(1,1,supplied)!!;
    check(result.consumed == supplied && result.remaining == 0, "Horizontal float rounding charges the actual float input and cannot reverse residual sign");
    tree.close()!!;
}
fn void wheel_and_input(el::Tree* tree)
{
    horizontal(tree)!!;
    input::Event event={.kind=input::Kind.WHEEL_HORIZONTAL,.x=1,.y=1,.delta=0.25};
    check(event.valid(), "Horizontal wheel is a public typed point event");
    (void)tree.dispatch(event)!!; horizontal(tree)!!;
    check(tree.scroll_info_x(root_id(tree))!!.offset == 12, "Positive fractional horizontal detent scrolls right at existing prototype sensitivity");
    event.delta=-0.25; (void)tree.dispatch(event)!!; horizontal(tree)!!;
    check(!tree.scroll_info_x(root_id(tree))!!.offset, "Negative horizontal detent returns content left");
    input::ModifierState modifiers;
    (void)modifiers.update({.kind=input::Kind.MODIFIERS_CHANGED,.modifiers=input::SHIFT})!!;
    (void)modifiers.update(event)!!;
    check(modifiers.update({.kind=input::Kind.MODIFIERS_CHANGED})!! == input::Key.NONE, "Horizontal wheel prevents a held modifier from becoming a standalone tap");
    input::bindings::Keymap map;
    input::bindings::Stroke[2] sequence={{input::Key.K,input::CONTROL},{input::Key.R,input::CONTROL}};
    (void)map.bind_sequence(sequence[..],(ui::Action)9,(input::bindings::Context)0)!!;
    el::ChordResult* result=mem::new(el::ChordResult); defer mem::free(result);
    tree.key_chords(&map,{.kind=input::Kind.KEY_DOWN,.key=input::Key.K,.modifiers=input::CONTROL},0,result)!!;
    check(result.pending, "Chord prefix can wait on the scroll tree");
    tree.key_chords(&map,event,1,result)!!;
    check(!result.pending && tree.chord_wait(1)!! == uint::max, "Horizontal wheel retires pending shortcut authority like vertical wheel");
}
fn void run()
{
    gpui::App app; app.init()!!; el::Tree tree; tree.init(&app)!!;
    horizontal_state(&tree); reverse_ranges(&tree); diagonal(&tree);
    // Reset signed offsets through a disabled-axis commit before input fixture.
    horizontal(&tree,6,false,true,false)!!; wheel_and_input(&tree);
    tree.close()!!; nested(&app); visual(&app); quantization(&app); app.close()!!;
    io::printn("Two-axis scroll V101 checks passed: independent signed ranges/offsets, diagonal/nested residual, staged failures, shared clips/hits/paint, axis/shrink rollback and horizontal wheel input");
}
