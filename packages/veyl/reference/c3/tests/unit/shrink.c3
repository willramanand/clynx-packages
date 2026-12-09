module shrink_checks;
import ui, ui::elements, gpui, std::math, std::io, libc;
alias el = module ui::elements;
const ROOT = (el::Key)1;
const A = (el::Key)2;
const B = (el::Key)3;
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("SHRINK CHECK FAILED: %s", message); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch err = #expression) return err == expected;
    return false;
}
fn bool near(float a, float b) => math::abs(a - b) < 0.002f;
fn void? row(el::Tree* tree, float width, el::Element first, el::Element second, float gap, float wanted_first, float wanted_second)
{
    tree.@frame({0, 0, width, 40}, el::box(ROOT, 0).row(0, gap).align(el::Align.START); el::Frame frame)
    {
        el::Node a = frame.add(frame.root()!, first)!;
        el::Node b = frame.add(frame.root()!, second)!;
        frame.layout()!;
        ui::Rect r = frame.bounds(a)!;
        ui::Rect s = frame.bounds(b)!;
        float boundary=math::ceil(wanted_first-0.5f);
        float second_origin=math::ceil(wanted_first+gap-0.5f);
        float end=math::ceil(wanted_first+gap+wanted_second-0.5f);
        if (!near(r.width,boundary) || !near(s.width,end-second_origin)) io::eprintfn("Shrink actual=(%f,%f,x=%f), raw golden=(%f,%f), width=%f",r.width,s.width,s.x,wanted_first,wanted_second,width);
        check(near(r.width, boundary) && near(s.width, end-second_origin) && near(s.x, r.width + gap),
            "Resolved weighted shrink, fixed gap and cursor match the admitted sizes");
        frame.prepaint()!; frame.paint()!; frame.commit()!;
    }!;
}
fn void run()
{
    gpui::App app; app.init()!!;
    el::Tree tree; tree.init(&app)!!;
    el::Element a = el::box(A, 20).width(el::px(100)).shrink();
    el::Element b = el::box(B, 20).width(el::px(100)).shrink();
    row(&tree, 150, a, b, 0, 75, 75)!!;
    row(&tree, 150, a, b.shrink(3), 0, 87.5f, 62.5f)!!;
    row(&tree, 100, a, b.width(el::px(50)), 0, 66.666667f, 33.333333f)!!;
    row(&tree, 100, a.width(el::px(100).between(90, 100)), b, 0, 90, 10)!!;
    row(&tree, 150, a.shrink(0), b, 0, 100, 50)!!;
    row(&tree, 150, a.width(el::px(200)).shrink(0), b, 0, 200, 0)!!;
    row(&tree, 100, a.shrink(0), b.shrink(0), 0, 100, 100)!!;
    row(&tree, 30, a.width(el::px(10)), b.width(el::px(10)), 20, 5, 5)!!;
    row(&tree, 10, a.width(el::px(10)), b.width(el::px(10)), 20, 0, 0)!!;
    row(&tree, 100, a.width(el::percent(1)), b.width(el::px(50)), 0, 66.666667f, 33.333333f)!!;
    row(&tree, 60, el::box(A, 20).label("ABC", 2, ui::rgb(0xffffff)).clip().shrink(), b.width(el::px(50)),
        0, 36, 24)!!;
    row(&tree, 60, el::box(A,20).column(0,0).label("ABC",2,ui::rgb(0xffffff)).scroll_x().shrink(),b.width(el::px(50)),0,25.116279f,34.883721f)!!;
    float huge = (float)math::FLOAT_MAX;
    check(@fault_is(row(&tree,100,a.shrink(huge),b.shrink(huge),0,50,50),el::INVALID_ELEMENT),
        "Unrepresentable native coefficient sum rejects rather than publishing collapsed boxes");
    tree.@frame({0, 0, 100, 100}, el::box(ROOT, 0).column(0, 0); el::Frame frame)
    {
        el::Node first = frame.add(frame.root()!!, el::box(A, 100).shrink())!!;
        el::Node second = frame.add(frame.root()!!, el::box(B, 100).shrink())!!;
        frame.layout()!!;
        check(frame.bounds(first)!!.height == 50 && frame.bounds(second)!!.height == 50 && frame.bounds(second)!!.y == 50,
            "Scaled shrink also distributes column height deficit");
        frame.prepaint()!!; frame.paint()!!; frame.commit()!!;
    }!!;
    tree.@frame({0, 0, 100, 100}, el::box(ROOT, 0).column(0, 0).scroll_y(); el::Frame frame)
    {
        el::Node first = frame.add(frame.root()!!, el::box(A, 100).height(el::px(100).between(60, 100)).shrink().bg(ui::rgb(0xffffff)))!!;
        el::Node second = frame.add(frame.root()!!, el::box(B, 100).height(el::px(100).between(60, 100)).shrink())!!;
        frame.layout()!!;
        check(frame.bounds(first)!!.height == 60 && frame.bounds(second)!!.height == 60 && frame.bounds(second)!!.y == 60,
            "Minimum floors preserve unresolved overflow rather than producing negative sizes");
        frame.prepaint()!!; frame.paint()!!; frame.commit()!!;
    }!!;
    el::Key[1] path = {ROOT};
    check(tree.scroll_info(tree.find(path[..])!!)!!.limit == 20, "Vertical scroll range uses post-shrink child extent");
    float committed_height = tree.quads()!![0].height;
    tree.@frame({0, 0, 100, 100}, el::box(ROOT, 0).row(0, 0); el::Frame frame)
    {
        check(@fault_is(frame.add(frame.root()!!, a.shrink(-1)), el::INVALID_ELEMENT), "Negative shrink weights reject at descriptor admission");
        huge *= 2;
        check(@fault_is(frame.add(frame.root()!!, b.shrink(huge)), el::INVALID_ELEMENT), "Nonfinite shrink weights reject before distribution");
    }!!;
    check(tree.quads()!![0].height == committed_height && tree.scroll_info(tree.find(path[..])!!)!!.limit == 20,
        "Failed shrink frame preserves committed paint and scroll state");
    tree.close()!!; app.close()!!;
    io::printn("Flex shrink checks passed: resolved-basis weights, min freezing, fixed/gap overflow, row/column/percent/content, large weights and rollback");
}
