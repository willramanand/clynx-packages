module position_checks;
import ui, ui::elements, gpui, gpu, std::math, std::io, libc;
alias el = module ui::elements;
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("POSITION CHECK FAILED: %s", message); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch err = #expression) return err == expected;
    return false;
}
fn bool near(float a, float b) => math::abs(a - b) < 0.002f;
fn void flow_exclusion(el::Tree* tree)
{
    tree.@frame({0, 0, 100, 80}, el::box((el::Key)1, 0).row(0, 10).wrap(5); el::Frame f)
    {
        (void)f.add(f.root()!!, el::box((el::Key)10, 300).width(el::px(300)).absolute().grow(100).shrink())!!;
        el::Node a = f.add(f.root()!!, el::box((el::Key)2, 20).width(el::px(20)).grow())!!;
        (void)f.add(f.root()!!, el::box((el::Key)11, 300).width(el::px(300)).absolute().grow(100))!!;
        el::Node b = f.add(f.root()!!, el::box((el::Key)3, 30).width(el::px(20)).grow())!!;
        el::Node last = f.add(f.root()!!, el::box((el::Key)12, 300).width(el::px(300)).absolute().grow(100).shrink())!!;
        f.layout()!!;
        check(f.bounds(a)!!.width == 45 && f.bounds(b)!!.width == 45 && f.bounds(b)!!.x == 55 && f.bounds(b)!!.y == 0 && f.bounds(last)!!.width == 300,
            "Interleaved absolute children contribute no flex weights, gaps or wrapping bases");
        f.prepaint()!!; f.paint()!!; f.commit()!!;
    }!!;
    tree.@frame({0, 0, 100, 100}, el::box((el::Key)1, 0).column(0, 0); el::Frame f)
    {
        el::Node panel = f.add(f.root()!!, el::box((el::Key)2, 0).height(el::content()).column(0, 10))!!;
        (void)f.add(panel, el::box((el::Key)2, 20))!!;
        (void)f.add(panel, el::box((el::Key)3, 80).absolute())!!;
        el::Node tail = f.add(f.root()!!, el::box((el::Key)3, 10))!!;
        f.layout()!!;
        check(f.bounds(panel)!!.height == 20 && f.bounds(tail)!!.y == 20,
            "Absolute height/gap do not enlarge intrinsic content ancestors");
        f.prepaint()!!; f.paint()!!; f.commit()!!;
    }!!;
}
fn void anchors(el::Tree* tree)
{
    tree.@frame({10, 20, 200, 100}, el::box((el::Key)1, 0).column(10, 0); el::Frame f)
    {
        el::Node end = f.add(f.root()!!, el::box((el::Key)2, 20).width(el::px(30)).absolute().right(el::percent(0.1f)).bottom(el::px(5)))!!;
        el::Node fill = f.add(f.root()!!, el::box((el::Key)3, 0).height(el::content()).absolute()
            .left(el::px(5)).right(el::px(15)).top(el::px(10)).bottom(el::px(20)))!!;
        el::Node bounded = f.add(f.root()!!, el::box((el::Key)4, 10).width(el::content().between(0, 50)).absolute()
            .left(el::px(5)).right(el::px(15)).top(el::px(2)))!!;
        el::Node fixed = f.add(f.root()!!, el::box((el::Key)5, 10).width(el::px(30)).absolute()
            .left(el::px(5)).right(el::px(15)))!!;
        el::Node negative = f.add(f.root()!!, el::box((el::Key)6, 10).width(el::px(10)).absolute()
            .left(el::percent(-0.1f)).top(el::px(-5)))!!;
        f.layout()!!;
        ui::Rect r = f.bounds(end)!!;
        check(r.x == 160 && r.y == 95 && r.width == 30 && r.height == 20, "Absolute end anchors use Taffy padding-box containing block");
        r = f.bounds(fill)!!;
        check(r.x == 15 && r.y == 30 && r.width == 180 && r.height == 70, "Opposing insets stretch only content-sized dimensions");
        check(f.bounds(bounded)!!.width == 50 && f.bounds(bounded)!!.x == 15 && f.bounds(fixed)!!.width == 30 && f.bounds(fixed)!!.x == 15,
            "Min/max constrain anchored fill and explicit size retains leading-edge precedence");
        check(near(f.bounds(negative)!!.x, -10) && f.bounds(negative)!!.y == 15, "Signed pixel/percentage offsets allow finite positioning outside content origin");
        f.prepaint()!!; f.paint()!!; f.commit()!!;
    }!!;
    tree.@frame({0, 0, 100, 100}, el::box((el::Key)1, 0).column(0, 5); el::Frame f)
    {
        el::Node relative = f.add(f.root()!!, el::box((el::Key)2, 20).column(0, 0).relative().right(el::px(-10)).bottom(el::percent(-0.1f)))!!;
        el::Node descendant = f.add(relative, el::box((el::Key)2, 10))!!;
        el::Node tail = f.add(f.root()!!, el::box((el::Key)3, 10))!!;
        f.layout()!!;
        check(f.bounds(relative)!!.x == 10 && f.bounds(relative)!!.y == 10 && f.bounds(descendant)!!.x == 10 && f.bounds(descendant)!!.y == 10 && f.bounds(tail)!!.y == 25,
            "Relative offsets translate descendants while preserving original sibling flow space");
        f.prepaint()!!; f.paint()!!; f.commit()!!;
    }!!;
}
fn void transaction(el::Tree* tree)
{
    tree.@frame({0, 0, 100, 30}, el::box((el::Key)1, 0).column(0, 0).scroll_y(); el::Frame f)
    {
        (void)f.add(f.root()!!, el::box((el::Key)2, 20).width(el::px(100)).bg(ui::rgb(0xffffff)).on_click((ui::Action)1))!!;
        el::Node overlay = f.add(f.root()!!, el::box((el::Key)3, 20).width(el::px(50)).column(0, 0).absolute().top(el::px(20))
            .bg(ui::rgb(0x112233)).on_click((ui::Action)2))!!;
        (void)f.add(overlay, el::box((el::Key)2, 10).absolute().left(el::px(5)).top(el::px(2)).width(el::px(10)))!!;
        f.finish()!!;
    }!!;
    el::Key[1] path = {(el::Key)1};
    el::Key[2] overlay_path = {(el::Key)1, (el::Key)3};
    el::ElementId root = tree.find(path[..])!!;
    el::ElementId overlay = tree.find(overlay_path[..])!!;
    check(tree.scroll_info(root)!!.limit == 10 && tree.hit(5, 25)!!.id.equals(overlay) && tree.quads()!![1].height == 10,
        "Positioned extents drive scroll range and clipped hits/paint in declaration order");
    sz count = tree.quads()!!.len;
    tree.@frame({0, 0, 100, 30}, el::box((el::Key)1, 0).column(0, 0); el::Frame f)
    {
        check(@fault_is(f.add(f.root()!!, el::box((el::Key)2, 10).absolute().left(el::content())), el::INVALID_ELEMENT), "Content inset rejects");
        check(@fault_is(f.add(f.root()!!, el::box((el::Key)2, 10).absolute().right(el::px(1).between(0, 2))), el::INVALID_ELEMENT), "Constrained inset rejects");
        float huge = (float)math::FLOAT_MAX;
        (void)f.add(f.root()!!, el::box((el::Key)2, 10).absolute().left(el::percent(huge)))!!;
        check(@fault_is(f.layout(), el::INVALID_ELEMENT), "Resolved inset overflow rejects before publication");
    }!!;
    check(tree.find(overlay_path[..])!!.equals(overlay) && tree.quads()!!.len == count && tree.hit(5, 25)!!.id.equals(overlay),
        "Failed positioned frame preserves committed identity, hit/paint and scroll authority");
    tree.@frame({0, 0, 100, 100}, el::box((el::Key)1, 0).row(0, 10).wrap(); el::Frame f)
    {
        el::Node wrapper = f.add(f.root()!!, el::box((el::Key)2, 0).height(el::content()).absolute().left(el::px(10)).right(el::px(10)).row(0, 0).wrap(5))!!;
        (void)f.add(wrapper, el::box((el::Key)2, 20).width(el::px(60)))!!;
        (void)f.add(wrapper, el::box((el::Key)3, 20).width(el::px(60)))!!;
        f.layout()!!;
        check(f.bounds(wrapper)!!.width == 80 && f.bounds(wrapper)!!.height == 45,
            "All-absolute child list remains valid and anchored wrappers measure their content cross size");
        f.prepaint()!!; f.paint()!!; f.commit()!!;
    }!!;
}
fn void run()
{
    gpui::App app; app.init()!!;
    el::Tree tree; tree.init(&app)!!;
    flow_exclusion(&tree); anchors(&tree); transaction(&tree);
    tree.close()!!; app.close()!!;
    io::printn("Position checks passed: relative flow retention, absolute flex/intrinsic exclusion, signed edge anchors, constrained fill, nested wrap, scroll/hit/paint and rollback");
}
