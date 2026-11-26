module wrap_checks;
import ui, ui::elements, gpui, input, std::math, std::io, libc;
alias el = module ui::elements;
const ROOT = (el::Key)1;
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("WRAP CHECK FAILED: %s", message); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch err = #expression) return err == expected;
    return false;
}
fn bool near(float a, float b) => math::abs(a - b) < 0.002f;
fn void rows(el::Tree* tree)
{
    tree.@frame({10, 20, 100, 100}, el::box(ROOT, 0).row(0, 10).wrap(4).align(el::Align.END); el::Frame f)
    {
        el::Node a = f.add(f.root()!!, el::box((el::Key)2, 10).width(el::px(45)))!!;
        el::Node b = f.add(f.root()!!, el::box((el::Key)3, 20).width(el::px(45)))!!;
        el::Node c = f.add(f.root()!!, el::box((el::Key)4, 15).width(el::px(30)).grow())!!;
        f.layout()!!;
        check(f.bounds(a)!!.x == 10 && f.bounds(a)!!.y == 30 && f.bounds(b)!!.x == 65 && f.bounds(b)!!.y == 20,
            "Exact-fit bases share a line and cross alignment uses its tallest item");
        check(f.bounds(c)!!.x == 10 && f.bounds(c)!!.y == 44 && f.bounds(c)!!.width == 100,
            "Next line begins after natural cross extent plus line gap and grows independently");
        f.prepaint()!!; f.paint()!!; f.commit()!!;
    }!!;
    tree.@frame({0, 0, 100, 100}, el::box(ROOT, 0).row(0, 10).wrap(3).justify(el::Justify.CENTER); el::Frame f)
    {
        el::Node a = f.add(f.root()!!, el::box((el::Key)2, 12).width(el::px(150)).shrink())!!;
        el::Node b = f.add(f.root()!!, el::box((el::Key)3, 20).width(el::px(30)))!!;
        f.layout()!!;
        check(f.bounds(a)!!.width == 100 && f.bounds(a)!!.y == 0 && f.bounds(b)!!.x == 35 && f.bounds(b)!!.y == 15,
            "Oversized item owns a line, opts into shrink, and next line justifies independently");
        f.prepaint()!!; f.paint()!!; f.commit()!!;
    }!!;
    tree.@frame({0, 0, 100, 100}, el::box(ROOT, 0).row(0, 5).wrap(2); el::Frame f)
    {
        el::Node a = f.add(f.root()!!, el::box((el::Key)2, 0).height(el::content()).width(el::px(40)).label("a", 1, ui::rgb(0xffffff)))!!;
        el::Node b = f.add(f.root()!!, el::box((el::Key)3, 20).width(el::px(40)))!!;
        el::Node c = f.add(f.root()!!, el::box((el::Key)4, 0).height(el::content()).width(el::px(60)).label("b", 1, ui::rgb(0xffffff)))!!;
        f.layout()!!;
        check(f.bounds(a)!!.height == 20 && f.bounds(b)!!.height == 20 && f.bounds(c)!!.height == 7 && f.bounds(c)!!.y == 22,
            "Content items stretch within their own natural line, without filling the viewport");
        f.prepaint()!!; f.paint()!!; f.commit()!!;
    }!!;
}
fn void columns_and_content(el::Tree* tree)
{
    tree.@frame({0, 0, 200, 100}, el::box(ROOT, 0).row(0, 0).align(el::Align.START); el::Frame f)
    {
        el::Node column = f.add(f.root()!!, el::box((el::Key)2, 100).column(0, 0).wrap(7))!!;
        el::Node a = f.add(column, el::box((el::Key)2, 50).width(el::px(10)))!!;
        el::Node b = f.add(column, el::box((el::Key)3, 50).width(el::px(20)))!!;
        el::Node c = f.add(column, el::box((el::Key)4, 25).width(el::px(30)))!!;
        f.layout()!!;
        check(f.bounds(column)!!.width == 57 && f.bounds(a)!!.x == 0 && f.bounds(b)!!.y == 50 && f.bounds(c)!!.x == 27,
            "Column wrapping measures content width from assigned height and line widths");
        f.prepaint()!!; f.paint()!!; f.commit()!!;
    }!!;
    tree.@frame({0, 0, 110, 100}, el::box(ROOT, 0).column(0, 2); el::Frame f)
    {
        el::Node row = f.add(f.root()!!, el::box((el::Key)2, 0).height(el::content()).row(5, 10).wrap(3))!!;
        (void)f.add(row, el::box((el::Key)2, 20).width(el::px(45)))!!;
        (void)f.add(row, el::box((el::Key)3, 10).width(el::px(45)))!!;
        (void)f.add(row, el::box((el::Key)4, 30).width(el::px(45)))!!;
        el::Node tail = f.add(f.root()!!, el::box((el::Key)3, 10))!!;
        f.layout()!!;
        check(f.bounds(row)!!.width == 110 && f.bounds(row)!!.height == 63 && f.bounds(tail)!!.y == 65,
            "Auto-height row remeasures from stretched width, padding and natural line heights before next sibling placement");
        f.prepaint()!!; f.paint()!!; f.commit()!!;
    }!!;
    tree.@frame({0, 0, 100, 100}, el::box(ROOT, 0).column(0, 0); el::Frame f)
    {
        el::Node row = f.add(f.root()!!, el::box((el::Key)2, 0).height(el::content()).row(0, 0).wrap())!!;
        el::Node a = f.add(row, el::box((el::Key)2, 20).width(el::percent(0.5f)))!!;
        el::Node b = f.add(row, el::box((el::Key)3, 0).height(el::percent(0.5f)).width(el::percent(0.5f)))!!;
        f.layout()!!;
        check(f.bounds(row)!!.height == 20 && f.bounds(a)!!.width == 50 && f.bounds(b)!!.height == 10 && f.bounds(b)!!.x == 50,
            "Percent main bases resolve before split; cyclic intrinsic cross percentage contributes zero then resolves against final box");
        f.prepaint()!!; f.paint()!!; f.commit()!!;
    }!!;
    tree.@frame({0, 0, 200, 100}, el::box(ROOT, 0).row(0, 0).wrap(); el::Frame f)
    {
        el::Node nested = f.add(f.root()!!, el::box((el::Key)2, 0).height(el::content()).width(el::px(50)).grow().row(0, 0).wrap())!!;
        (void)f.add(nested, el::box((el::Key)2, 10).width(el::px(80)))!!;
        (void)f.add(nested, el::box((el::Key)3, 20).width(el::px(80)))!!;
        f.layout()!!;
        check(f.bounds(nested)!!.width == 200 && f.bounds(nested)!!.height == 20,
            "Nested wrapper content cross is remeasured after per-line growth changes its main size");
        f.prepaint()!!; f.paint()!!; f.commit()!!;
    }!!;
}
fn void scroll_and_failure(el::Tree* tree)
{
    tree.@frame({0, 0, 100, 25}, el::box(ROOT, 0).row(0, 0).wrap(5).scroll_y(); el::Frame f)
    {
        (void)f.add(f.root()!!, el::box((el::Key)2, 20).width(el::px(60)).bg(ui::rgb(0xffffff)).on_click((ui::Action)1))!!;
        (void)f.add(f.root()!!, el::box((el::Key)3, 20).width(el::px(60)).bg(ui::rgb(0xffffff)).on_click((ui::Action)2))!!;
        f.finish()!!;
    }!!;
    el::Key[1] root_path = {ROOT};
    el::Key[2] child_path = {ROOT, (el::Key)3};
    el::ElementId root = tree.find(root_path[..])!!;
    el::ElementId child = tree.find(child_path[..])!!;
    check(tree.scroll_info(root)!!.limit == 20 && tree.hit(5, 24)!!.action == (ui::Action)0 && tree.quads()!!.len == 1,
        "Wrapped vertical extent creates scroll range while hidden hits and paint share clip");
    (void)tree.scroll(5, 5, 20)!!;
    tree.@frame({0, 0, 100, 25}, el::box(ROOT, 0).row(0, 0).wrap(5).scroll_y(); el::Frame f)
    {
        (void)f.add(f.root()!!, el::box((el::Key)2, 20).width(el::px(60)).bg(ui::rgb(0xffffff)).on_click((ui::Action)1))!!;
        (void)f.add(f.root()!!, el::box((el::Key)3, 20).width(el::px(60)).bg(ui::rgb(0xffffff)).on_click((ui::Action)2))!!;
        f.finish()!!;
    }!!;
    check(tree.find(child_path[..])!!.equals(child) && tree.hit(5, 10)!!.action == (ui::Action)2 && tree.quads()!![0].y == 5,
        "Rebuilt wrapper retains keyed identity and scroll offset with matching visible hit/paint");
    sz count = tree.quads()!!.len;
    tree.@frame({0, 0, 100, 25}, el::box(ROOT, 0).row(0, 0).wrap(); el::Frame f)
    {
        check(@fault_is(f.add(f.root()!!, el::box((el::Key)2, 10).row(0, 0).wrap(-1)), el::INVALID_ELEMENT), "Negative line gap rejects");
        check(@fault_is(f.add(f.root()!!, el::box((el::Key)2, 10).wrap()), el::INVALID_ELEMENT), "Wrapping leaf rejects");
        float huge = (float)math::FLOAT_MAX;
        (void)f.add(f.root()!!, el::box((el::Key)2, huge).width(el::px(100)))!!;
        (void)f.add(f.root()!!, el::box((el::Key)3, huge).width(el::px(100)))!!;
        check(@fault_is(f.layout(), el::INVALID_ELEMENT), "Nonrepresentable wrapped geometry rejects before publication");
    }!!;
    check(tree.find(child_path[..])!!.equals(child) && tree.quads()!!.len == count && tree.scroll_info(root)!!.offset == 20,
        "Failed wrapped frame preserves prior identity, paint and scroll state");
    tree.@frame({0, 0, 0, 0}, el::box(ROOT, 0).row(0, 0).wrap(); el::Frame f)
    {
        for (uint i = 0; i < 63; i++) (void)f.add(f.root()!!, el::box((el::Key)(i + 2), 0).width(el::px(1)))!!;
        f.finish()!!;
    }!!;
    check(tree.quads()!!.len == 0, "Maximum sibling lines in zero viewport remain bounded and fully culled");
}
fn void run()
{
    gpui::App app; app.init()!!;
    el::Tree tree; tree.init(&app)!!;
    rows(&tree); columns_and_content(&tree); scroll_and_failure(&tree);
    tree.close()!!; app.close()!!;
    io::printn("Wrap checks passed: row/column lines, per-line flex/alignment, content cross sizing, nested reflow, percent/zero/overflow, scroll/hit/paint and rollback");
}
