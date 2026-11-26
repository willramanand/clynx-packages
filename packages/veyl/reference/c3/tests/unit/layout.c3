module layout_checks;
import ui, ui::elements, gpui, std::io, std::math, libc;
import ui::layout;
alias el = module ui::elements;
alias native_layout = module ui::layout;
const ROOT = (el::Key)1;
const A = (el::Key)2;
const B = (el::Key)3;
fn void check(bool condition, String message)
{
    if (!condition) { io::eprintfn("LAYOUT CHECK FAILED: %s", message); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch err = #expression)
    {
        if (err != expected) io::eprintfn("Layout fault mismatch: got %s, expected %s",err,expected);
        return err == expected;
    }
    return false;
}
fn bool near(float a, float b) => math::abs(a - b) < 0.002f;
fn void sizes_and_measurement(el::Tree* tree)
{
    tree.@frame({10, 20, 300, 200}, el::box(ROOT, 0).column(10, 5); el::Frame f)
    {
        el::Node root = f.root()!!;
        el::Node row = f.add(root, el::box(A, 0).height(el::content()).row(5, 10))!!;
        el::Node text = f.add(row, el::box(A, 0).height(el::content()).label("ABC", 2, ui::rgb(0xffffff)))!!;
        el::Node fixed = f.add(row, el::box(B, 30).width(el::px(50)))!!;
        el::Node half = f.add(root, el::box(B, 0).height(el::percent(0.25f)).width(el::percent(0.5f)))!!;
        f.layout()!!;
        ui::Rect r = f.bounds(row)!!;
        check(r.x == 20 && r.y == 30 && r.width == 280 && r.height == 40, "Nested content height includes padding and tallest child");
        r = f.bounds(text)!!;
        check(r.x == 25 && r.y == 35 && r.width == 36 && r.height == 30, "Row measures text width and stretches content height");
        r = f.bounds(fixed)!!;
        check(r.x == 71 && r.width == 50 && r.height == 30, "Row cursor includes measured width and gap");
        r = f.bounds(half)!!;
        check(r.x == 20 && r.y == 75 && r.width == 140 && r.height == 45, "Percentages use parent content dimensions");
        f.prepaint()!!; f.paint()!!; f.commit()!!;
    }!!;
    // Percentage contribution is zero during intrinsic measurement, then resolves
    // against the assigned box. This rule makes cyclic content/percent sizing finite.
    tree.@frame({0, 0, 200, 100}, el::box(ROOT, 0).column(0, 0).align(el::Align.START); el::Frame f)
    {
        el::Node row = f.add(f.root()!!, el::box(A, 20).row(0, 0))!!;
        (void)f.add(row, el::box(A, 20).width(el::px(80)))!!;
        el::Node fraction = f.add(row, el::box(B, 20).width(el::percent(0.5f)))!!;
        f.layout()!!;
        check(f.bounds(row)!!.width == 80 && f.bounds(fraction)!!.width == 40, "Intrinsic percentage rule is explicit and deterministic");
        f.prepaint()!!; f.paint()!!; f.commit()!!;
    }!!;
}
fn void grow_and_alignment(el::Tree* tree)
{
    tree.@frame({0, 0, 300, 100}, el::box(ROOT, 0).row(10, 10).align(el::Align.CENTER); el::Frame f)
    {
        el::Node root = f.root()!!;
        el::Node a = f.add(root, el::box(A, 20).width(el::px(20).between(20, 40)).grow())!!;
        el::Node b = f.add(root, el::box(B, 40).width(el::px(20)).grow(3))!!;
        f.layout()!!;
        ui::Rect first = f.bounds(a)!!;
        ui::Rect second = f.bounds(b)!!;
        check(near(first.width, 40) && near(second.width, 230), "Max-frozen grow item redistributes unused free space");
        check(near(first.y, 40) && near(second.y, 30) && near(second.x, 60), "Cross-axis center and main-axis gap use final sizes");
        f.prepaint()!!; f.paint()!!; f.commit()!!;
    }!!;
    tree.@frame({0, 0, 100, 100}, el::box(ROOT, 0).column(0, 10).justify(el::Justify.SPACE_BETWEEN).align(el::Align.END); el::Frame f)
    {
        el::Node root = f.root()!!;
        el::Node a = f.add(root, el::box(A, 20).width(el::px(30)))!!;
        el::Node b = f.add(root, el::box(B, 30).width(el::px(40)))!!;
        f.layout()!!;
        check(f.bounds(a)!!.x == 70 && f.bounds(a)!!.y == 0 && f.bounds(b)!!.x == 60 && f.bounds(b)!!.y == 70,
            "Column end alignment and space-between share remaining space");
        f.prepaint()!!; f.paint()!!; f.commit()!!;
    }!!;
    tree.@frame({0, 0, 100, 100}, el::box(ROOT, 0).column(0, 0); el::Frame f)
    {
        el::Node root = f.root()!!;
        el::Node a = f.add(root, el::box(A, 0).height(el::px(0)).grow())!!;
        el::Node b = f.add(root, el::box(B, 0).height(el::px(0)).grow(3))!!;
        f.layout()!!;
        check(f.bounds(a)!!.height == 25 && f.bounds(b)!!.height == 75 && f.bounds(b)!!.y == 25,
            "Weighted growth works on column main axis");
        f.prepaint()!!; f.paint()!!; f.commit()!!;
    }!!;
}
fn void overflow_and_transaction(el::Tree* tree)
{
    // Independent native solve: END is unsafe overflow alignment. The old
    // prototype clamped it to zero; the default frame now preserves Taffy.
    native_layout::Registry registry; registry.init(tree.app)!!;
    native_layout::Engine engine=registry.create()!!;
    native_layout::LayoutId[1] children={engine.request({.width=native_layout::pixels(120),.height=native_layout::pixels(80)})!!};
    native_layout::LayoutId native_root=engine.request({.width=native_layout::pixels(100),.height=native_layout::pixels(50),.align_items=native_layout::Align.END},children[..])!!;
    engine.compute(native_root,{native_layout::definite(100),native_layout::definite(50)})!!;
    check(engine.bounds(children[0])!!.y == -30,"Native END alignment retains negative overflow");
    tree.@frame({0,0,100,50},el::box(ROOT,0).row(0,0).align(el::Align.END); el::Frame f)
    {
        el::Node child=f.add(f.root()!!,el::box(A,80).width(el::px(120)))!!;
        f.layout()!!;
        check(f.bounds(child)!!.y == engine.bounds(children[0])!!.y,"Frame keeps native unsafe overflow alignment");
    }!!;
    engine.release()!!; registry.close()!!;
    tree.@frame({0, 0, 100, 50}, el::box(ROOT, 0).row(0, 0).scroll_y().align(el::Align.START); el::Frame f)
    {
        el::Node root = f.root()!!;
        el::Node a = f.add(root, el::box(A, 80).width(el::px(120)).bg(ui::rgb(0xffffff)).on_click((ui::Action)1))!!;
        f.layout()!!;
        check(f.bounds(a)!!.width == 120 && f.bounds(a)!!.height == 80 && f.bounds(a)!!.y == 0,
            "Fixed overflow stays nonnegative without implicit shrink");
        f.prepaint()!!; f.paint()!!; f.commit()!!;
    }!!;
    el::Key[1] root_path = {ROOT};
    el::ElementId root_id = tree.find(root_path[..])!!;
    check(tree.scroll_info(root_id)!!.limit == 30, "Row vertical overflow measures tallest child");
    (void)tree.scroll(1, 1, 20)!!;
    tree.@frame({0, 0, 100, 50}, el::box(ROOT, 0).row(0, 0).scroll_y(); el::Frame f)
    {
        (void)f.add(f.root()!!, el::box(A, 80).width(el::px(120)).bg(ui::rgb(0xffffff)).on_click((ui::Action)1))!!;
        f.finish()!!;
    }!!;
    check(tree.hit(1, 1)!!.action == (ui::Action)1 && tree.quads()!![0].height == 50, "Row scroll shares clipped hits and paint");
    sz count = tree.quads()!!.len;
    tree.@frame({0, 0, 100, 50}, el::box(ROOT, 0).column(0, 0); el::Frame f)
    {
        el::Node root = f.root()!!;
        check(@fault_is(f.add(root, el::box(B, 10).width(el::px(-1))), el::INVALID_ELEMENT), "Negative lengths reject before insertion");
        check(@fault_is(f.add(root, el::box(B, 10).width(el::px(1).between(4, 2))), el::INVALID_ELEMENT), "Reversed constraints reject");
        check(@fault_is(f.add(root, el::box(B, 10).grow(-1)), el::INVALID_ELEMENT), "Negative growth rejects");
        float huge = (float)math::FLOAT_MAX;
        (void)f.add(root, el::box(B, 10).width(el::percent(huge)))!!;
        check(@fault_is(f.layout(), el::INVALID_ELEMENT), "Resolved percentage overflow rejects");
        check(@fault_is(f.commit(), el::WRONG_PHASE), "Failed layout cannot commit");
    }!!;
    check(tree.find(root_path[..])!!.equals(root_id) && tree.quads()!!.len == count && tree.scroll_info(root_id)!!.offset == 20,
        "Layout failure preserves committed identity, output and scroll offset");
    tree.@frame({0, 0, 100, 50}, el::box(ROOT, 0).column(0, 0); el::Frame f)
    {
        el::Node zero = f.add(f.root()!!, el::box(A, 10).width(el::px(50).between(0, 0)))!!;
        f.layout()!!;
        check(f.bounds(zero)!!.width == 0, "Explicit zero max differs from unbounded sizing");
        f.prepaint()!!; f.paint()!!; f.commit()!!;
    }!!;
}
fn void run()
{
    gpui::App app; app.init()!!;
    el::Tree tree; tree.init(&app)!!;
    sizes_and_measurement(&tree);
    grow_and_alignment(&tree);
    overflow_and_transaction(&tree);
    tree.close()!!; app.close()!!;
    io::printn("Layout checks passed: measured rows/columns, percent/content sizing, constrained weighted growth, alignment, overflow, atomic failure");
}
