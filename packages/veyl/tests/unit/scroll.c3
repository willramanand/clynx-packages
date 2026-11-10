module scroll_checks;
import ui, ui::elements, gpui, std::io, std::math, libc;
alias el = module ui::elements;
const ROOT = (el::Key)1;
excuse { EXPECTED_EXIT }

fn void check(bool condition, String message)
{
    if (!condition) { io::eprintfn("SCROLL CHECK FAILED: %s", message); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch err = #expression) return err == expected;
    return false;
}
fn void? clipping_fault(ui::Scene* scene)
{
    scene.@clip({10, 10, 10, 10}) { return EXPECTED_EXIT~; }!;
}
fn void scene_clips()
{
    ui::Scene* scene = mem::new(ui::Scene);
    defer mem::free(scene);
    scene.@clip({10, 10, 10, 10})
    {
        scene.quad({0, 0, 40, 40}, ui::rgb(0xff0000))!!;
        scene.@clip({15, 5, 20, 10})
        {
            scene.quad({0, 0, 40, 40}, ui::rgb(0x00ff00))!!;
        }!!;
        scene.@clip({40, 40, 10, 10})
        {
            for (uint i = 0; i < 9000; i++) scene.quad({0, 0, 30, 30}, ui::rgb(0))!!;
        }!!;
        scene.add(ui::div({0, 0, 40, 40}).on_click((ui::Action)7))!!;
    }!!;
    check(!scene.clipping && scene.count == 3, "Invisible geometry uses no capacity and scopes restore");
    check(scene.quads[0].x == 10 && scene.quads[0].y == 10 && scene.quads[0].width == 10 && scene.quads[0].height == 10, "Partial quad is cropped exactly");
    check(scene.quads[1].x == 15 && scene.quads[1].y == 10 && scene.quads[1].width == 5 && scene.quads[1].height == 5, "Nested clips intersect");
    check(!scene.hit(9, 10) && scene.hit(10, 10) == (ui::Action)7 && !scene.hit(20, 10), "Flat scene hits share scoped clip");
    check(@fault_is(clipping_fault(scene), EXPECTED_EXIT) && !scene.clipping, "Fault exit restores clip");
    scene.quad({0, 0, 1, 1}, ui::rgb(0))!!;
    check(scene.quads[3].x == 0, "Prior scope does not clip later output");
    check(@fault_is(scene.add(ui::div({0, 0, -1, 0})), ui::INVALID_RECT), "Empty geometry still requires valid dimensions");
}

fn el::ElementId? root_id(el::Tree* tree, el::Key key = ROOT)
{
    el::Key[1] path = {key};
    return tree.find(path[..]);
}
fn void? build(el::Tree* tree, uint count, bool commit = true, el::Key key = ROOT)
{
    tree.@frame({0, 0, 100, 60}, el::box(key, 0).column(0, 0).scroll_y(); el::Frame frame)
    {
        el::Node root = frame.root()!;
        for (uint i = 0; i < count; i++)
        {
            (void)frame.add(root, el::box((el::Key)(i + 2), 20).bg(ui::rgb(0x445566)).on_click((ui::Action)(i + 1)))!;
        }
        frame.layout()!; frame.prepaint()!;
        if (commit) { frame.paint()!; frame.commit()!; }
    }!;
}
fn void tree_clips()
{
    gpui::App app;
    app.init()!!;
    el::Tree tree;
    tree.init(&app)!!;
    tree.@frame({0, 0, 100, 80}, el::box(ROOT, 0).column(0, 0); el::Frame frame)
    {
        el::Node root = frame.root()!!;
        el::Node clipped = frame.add(root, el::box((el::Key)2, 20).column(0, 0).clip())!!;
        (void)frame.add(clipped, el::box((el::Key)3, 40).bg(ui::rgb(0xff0000)).label("WWW", 8, ui::rgb(0xffffff)).on_click((ui::Action)1))!!;
        (void)frame.add(clipped, el::box((el::Key)4, 40).bg(ui::rgb(0x00ff00)).on_click((ui::Action)3))!!;
        (void)frame.add(root, el::box((el::Key)5, 20).bg(ui::rgb(0x0000ff)).on_click((ui::Action)2))!!;
        frame.finish()!!;
    }!!;
    check(tree.hit(1, 19)!!.action == (ui::Action)1 && tree.hit(1, 19)!!.bounds.height == 20, "Partial hit uses same clip as paint");
    check(tree.hit(1, 20)!!.action == (ui::Action)2 && !tree.hit(1, 40)!!.action, "Hidden descendant cannot escape ancestor clip");
    foreach (q : tree.quads()!!)
    {
        check(q.x >= 0 && q.y >= 0 && q.x + q.width <= 100 && q.y + q.height <= 80, "Every quad stays inside viewport");
        if (q.r > 0) check(q.y + q.height <= 20, "Background and partial glyph pixels share ancestor clip");
        check(q.g != 1 || q.r == 1, "Fully clipped green child emits no quads");
    }
    tree.close()!!;
    app.close()!!;
}

fn void retention()
{
    gpui::App app;
    app.init()!!;
    el::Tree tree;
    tree.init(&app)!!;
    build(&tree, 6)!!;
    el::ElementId id = root_id(&tree)!!;
    check(tree.scroll_info(id)!!.offset == 0 && tree.scroll_info(id)!!.limit == 60, "Direct-child extent sets range");
    (void)tree.pointer({1, 1, true, false, true, false})!!;
    el::ScrollResult result = tree.scroll(1, 1, 25)!!;
    check(result.consumed == 25 && result.remaining == 0 && tree.scroll_info(id)!!.offset == 25, "Scroll changes requested offset");
    check(@fault_is(tree.hit(1, 1), el::STALE_LAYOUT), "Stale hit map cannot be queried");
    check(tree.pointer({1, 1, false, true, false, false})!! == (ui::Action)0, "Scroll cancels held press and blocks stale activation");
    check(@fault_is(tree.scroll(1, 1, 1), el::STALE_LAYOUT), "Scroll routing waits for rebuilt geometry");
    build(&tree, 6)!!;
    check(root_id(&tree)!!.equals(id) && tree.scroll_info(id)!!.offset == 25, "Keyed offset survives rebuild");
    check(tree.hit(1, 1)!!.action == (ui::Action)2 && tree.hit(1, 1)!!.bounds.y == 0 && tree.hit(1, 1)!!.bounds.height == 15, "Translated partial row has exact visible hit");
    result = tree.scroll(1, 1, 1000)!!;
    check(result.consumed == 35 && result.remaining == 965, "Bottom clamp returns residual");
    build(&tree, 6)!!;
    result = tree.scroll(1, 1, -1000)!!;
    check(result.consumed == -60 && result.remaining == -940, "Top clamp returns signed residual");
    build(&tree, 6)!!;
    (void)tree.scroll(1, 1, 30)!!;
    build(&tree, 6)!!;
    sz count = tree.quads()!!.len;
    build(&tree, 2, false)!!;
    check(tree.scroll_info(id)!!.offset == 30 && tree.scroll_info(id)!!.limit == 60 && tree.quads()!!.len == count, "Aborted shrink cannot publish clamp or output");
    build(&tree, 2)!!;
    check(tree.scroll_info(id)!!.offset == 0 && tree.scroll_info(id)!!.limit == 0, "Committed shrink clamps offset");
    build(&tree, 6, true, (el::Key)9)!!;
    check(@fault_is(tree.scroll_info(id), el::STALE_ELEMENT), "Removed scroller identity expires");
    build(&tree, 6)!!;
    check(!root_id(&tree)!!.equals(id) && tree.scroll_info(root_id(&tree)!!)!!.offset == 0, "Reappearing key gets fresh scroll state");
    float infinity = (float)math::FLOAT_MAX;
    infinity *= 2;
    check(@fault_is(tree.scroll(1, 1, infinity), el::INVALID_ELEMENT), "Nonfinite delta rejected");
    check(tree.scroll(100, 1, 25)!!.remaining == 25, "Right edge is outside scroll region");
    tree.close()!!;
    app.close()!!;
}

fn void? nested(el::Tree* tree, bool giant = false)
{
    tree.@frame({0, 0, 100, 100}, el::box(ROOT, 0).column(0, 0).scroll_y(); el::Frame frame)
    {
        el::Node root = frame.root()!;
        el::Node inner = frame.add(root, el::box((el::Key)2, 60).column(0, 0).scroll_y())!;
        for (uint i = 0; i < 5; i++) (void)frame.add(inner, el::box((el::Key)(i + 1), giant ? 40000000 : 20).bg(ui::rgb(0x445566)))!;
        (void)frame.add(root, el::box((el::Key)3, 100))!;
        check(@fault_is(tree.scroll(1, 1, 20), el::FRAME_BUSY), "Active frame rejects scroll mutation");
        frame.finish()!;
    }!;
}
fn void routing()
{
    gpui::App app;
    app.init()!!;
    el::Tree tree;
    tree.init(&app)!!;
    nested(&tree)!!;
    el::ElementId outer = root_id(&tree)!!;
    el::Key[2] path = {ROOT, (el::Key)2};
    el::ElementId inner = tree.find(path[..])!!;
    el::ScrollResult result = tree.scroll(1, 1, 75)!!;
    check(result.consumed == 75 && tree.scroll_info(inner)!!.offset == 40 && tree.scroll_info(outer)!!.offset == 35, "Inner consumes first and residual reaches parent");
    nested(&tree)!!;
    result = tree.scroll(1, 80, 100)!!;
    check(result.consumed == 25 && result.remaining == 75 && tree.scroll_info(inner)!!.offset == 40, "Outside inner viewport routes directly to outer");
    nested(&tree)!!;
    result = tree.scroll(1, 1, -30)!!;
    check(result.consumed == -30 && tree.scroll_info(inner)!!.offset == 40 && tree.scroll_info(outer)!!.offset == 30, "Fully clipped inner cannot intercept wheel");
    nested(&tree)!!;
    result = tree.scroll(1, 1, -80)!!;
    check(result.consumed == -70 && result.remaining == -10 && tree.scroll_info(inner)!!.offset == 0 && tree.scroll_info(outer)!!.offset == 0, "Reverse routing bubbles signed residual");
    nested(&tree, true)!!;
    (void)tree.scroll(1, 1, 100000000)!!;
    nested(&tree, true)!!;
    (void)tree.scroll(1, 80, 20)!!;
    nested(&tree, true)!!;
    result = tree.scroll(1, 1, 5)!!;
    check(result.consumed == 5 && result.remaining == 0 && tree.scroll_info(outer)!!.offset == 20,
        "Float rounding in a large inner offset cannot reverse-scroll its parent");
    tree.close()!!;
    app.close()!!;
}
fn void run()
{
    scene_clips(); tree_clips(); retention(); routing();
    io::printn("Clip/scroll checks passed: scoped crop/hits, glyph clipping, keyed offset/clamp/retirement, nested residual routing, stale-layout input guard");
}
