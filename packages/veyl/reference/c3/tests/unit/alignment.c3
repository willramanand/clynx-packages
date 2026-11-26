module alignment_checks;
import ui, ui::elements, gpui, std::io, libc;
alias el = module ui::elements;
const ROOT = (el::Key)1;
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("ALIGNMENT CHECK FAILED: %s", message); libc::exit(1); }
}
fn void axes(el::Tree* tree)
{
    tree.@frame({0, 0, 200, 100}, el::box(ROOT, 0).row(10, 10); el::Frame f)
    {
        el::Node start = f.add(f.root()!!, el::box((el::Key)2, 0).height(el::content()).width(el::px(30))
            .label("a", 1, ui::rgb(0xffffff)).align_self(el::Align.START))!!;
        el::Node center = f.add(f.root()!!, el::box((el::Key)3, 20).width(el::px(30)).align_self(el::Align.CENTER))!!;
        el::Node end = f.add(f.root()!!, el::box((el::Key)4, 30).width(el::px(30)).align_self(el::Align.END))!!;
        el::Node stretch = f.add(f.root()!!, el::box((el::Key)5, 0).height(el::content()).width(el::px(30))
            .label("a", 2, ui::rgb(0xffffff)).align_self(el::Align.STRETCH))!!;
        f.layout()!!;
        check(f.bounds(start)!!.y == 10 && f.bounds(start)!!.height == 7 && f.bounds(center)!!.y == 40 && f.bounds(end)!!.y == 60,
            "Row overrides place natural and fixed heights within the parent content cross axis");
        check(f.bounds(stretch)!!.y == 10 && f.bounds(stretch)!!.height == 80 && f.bounds(stretch)!!.x == 130 && f.bounds(center)!!.x == 50,
            "Explicit stretch fills content height while overrides preserve main-axis order and gaps");
        f.prepaint()!!; f.paint()!!; f.commit()!!;
    }!!;
    tree.@frame({0, 0, 200, 100}, el::box(ROOT, 0).column(10, 0); el::Frame f)
    {
        el::Node start = f.add(f.root()!!, el::box((el::Key)2, 10).label("abc", 2, ui::rgb(0xffffff)).align_self(el::Align.START))!!;
        el::Node end = f.add(f.root()!!, el::box((el::Key)3, 10).width(el::px(40)).align_self(el::Align.END))!!;
        el::Node center = f.add(f.root()!!, el::box((el::Key)4, 10).width(el::px(40)).align_self(el::Align.CENTER))!!;
        el::Node bounded = f.add(f.root()!!, el::box((el::Key)5, 10).width(el::content().between(0, 50)))!!;
        el::Node fixed = f.add(f.root()!!, el::box((el::Key)6, 10).width(el::px(20)).align_self(el::Align.STRETCH))!!;
        el::Node oversized = f.add(f.root()!!, el::box((el::Key)7, 10).width(el::content().between(250, 300)).align_self(el::Align.CENTER))!!;
        f.layout()!!;
        check(f.bounds(start)!!.width == 36 && f.bounds(start)!!.x == 10 && f.bounds(end)!!.x == 150 && f.bounds(center)!!.x == 80,
            "Column overrides preserve natural width and align fixed widths");
        check(f.bounds(bounded)!!.width == 50 && f.bounds(bounded)!!.x == 10 && f.bounds(fixed)!!.width == 20 && f.bounds(fixed)!!.x == 10,
            "Inherited stretch honors content max constraints and never expands an explicit dimension");
        check(f.bounds(oversized)!!.width == 250 && f.bounds(oversized)!!.x == -25 && f.bounds(oversized)!!.y == 60,
            "Native center alignment retains negative cross overflow without changing main-axis flow");
        f.prepaint()!!; f.paint()!!; f.commit()!!;
    }!!;
}
fn void wrapped(el::Tree* tree)
{
    tree.@frame({0, 0, 100, 100}, el::box(ROOT, 0).row(0, 0).wrap(3).align(el::Align.START); el::Frame f)
    {
        el::Node natural = f.add(f.root()!!, el::box((el::Key)2, 20).width(el::px(30)))!!;
        el::Node stretch = f.add(f.root()!!, el::box((el::Key)3, 0).height(el::content()).width(el::px(30))
            .label("a", 1, ui::rgb(0xffffff)).align_self(el::Align.STRETCH))!!;
        el::Node end = f.add(f.root()!!, el::box((el::Key)4, 10).width(el::px(30)).align_self(el::Align.END))!!;
        el::Node next = f.add(f.root()!!, el::box((el::Key)5, 0).height(el::content()).width(el::px(60))
            .label("a", 2, ui::rgb(0xffffff)).align_self(el::Align.STRETCH))!!;
        f.layout()!!;
        check(f.bounds(natural)!!.height == 20 && f.bounds(stretch)!!.height == 20 && f.bounds(end)!!.y == 10,
            "Explicit wrapped stretch overrides parent start and uses natural line extent");
        check(f.bounds(next)!!.y == 23 && f.bounds(next)!!.height == 14,
            "The next wrapped line measures its own extent instead of filling the viewport");
        f.prepaint()!!; f.paint()!!; f.commit()!!;
    }!!;
    tree.@frame({0, 0, 100, 100}, el::box(ROOT, 0).row(0, 0).wrap(); el::Frame f)
    {
        (void)f.add(f.root()!!, el::box((el::Key)2, 20).width(el::px(30)))!!;
        el::Node start = f.add(f.root()!!, el::box((el::Key)3, 0).height(el::content()).width(el::px(30))
            .label("a", 1, ui::rgb(0xffffff)).align_self(el::Align.START))!!;
        el::Node center = f.add(f.root()!!, el::box((el::Key)4, 10).width(el::px(30)).align_self(el::Align.CENTER))!!;
        f.layout()!!;
        check(f.bounds(start)!!.height == 7 && f.bounds(start)!!.y == 0 && f.bounds(center)!!.y == 5,
            "Wrapped start/center override inherited stretch independently");
        f.prepaint()!!; f.paint()!!; f.commit()!!;
    }!!;
    tree.@frame({0, 0, 100, 60}, el::box(ROOT, 0).column(0, 0).wrap(4).align(el::Align.START); el::Frame f)
    {
        (void)f.add(f.root()!!, el::box((el::Key)2, 20).width(el::px(40)))!!;
        el::Node stretch = f.add(f.root()!!, el::box((el::Key)3, 20).label("a", 1, ui::rgb(0xffffff)).align_self(el::Align.STRETCH))!!;
        el::Node center = f.add(f.root()!!, el::box((el::Key)4, 20).width(el::px(20)).align_self(el::Align.CENTER))!!;
        el::Node next = f.add(f.root()!!, el::box((el::Key)5, 20).width(el::px(10)))!!;
        f.layout()!!;
        check(f.bounds(stretch)!!.width == 40 && f.bounds(center)!!.x == 10 && f.bounds(next)!!.x == 44,
            "Column wrapping transposes per-item cross sizing and positioning");
        f.prepaint()!!; f.paint()!!; f.commit()!!;
    }!!;
}
fn void controls_and_publication(el::Tree* tree)
{
    tree.@frame({0, 0, 200, 80}, el::box(ROOT, 0).column(0, 0); el::Frame f)
    {
        el::Node button = f.add(f.root()!!, el::box((el::Key)2, 0).height(el::content()).row(4, 6).align_self(el::Align.START)
            .bg(ui::rgb(0x224466)).on_click((ui::Action)1))!!;
        (void)f.add(button, el::box((el::Key)2, 0).height(el::content()).label("abc", 1, ui::rgb(0xffffff)))!!;
        (void)f.add(button, el::box((el::Key)3, 16).width(el::px(16)))!!;
        f.layout()!!;
        check(f.bounds(button)!!.width == 48 && f.bounds(button)!!.height == 24,
            "Content-sized control groups keep natural label/icon width inside a stretching column");
        f.prepaint()!!; f.paint()!!; f.commit()!!;
    }!!;
    el::Key[2] path = {ROOT, (el::Key)2};
    el::ElementId id = tree.find(path[..])!!;
    tree.focus(id)!!;
    check(tree.hit(47, 23)!!.id.equals(id) && !tree.hit(49, 23)!!.action,
        "Committed pointer bounds follow the natural control width");
    sz count = tree.quads()!!.len;
    tree.@frame({0, 0, 200, 80}, el::box(ROOT, 0).column(0, 0); el::Frame f)
    {
        (void)f.add(f.root()!!, el::box((el::Key)2, 24).width(el::px(48)).align_self(el::Align.END)
            .bg(ui::rgb(0xff0000)).on_click((ui::Action)1))!!;
        f.layout()!!; f.prepaint()!!; f.paint()!!;
    }!!;
    check(tree.find(path[..])!!.equals(id) && tree.focused()!!.equals(id) && tree.quads()!!.len == count && tree.hit(47, 23)!!.id.equals(id),
        "Aborted alignment changes preserve committed identity, focus, paint and hits");
}
fn void run()
{
    gpui::App app; app.init()!!;
    el::Tree tree; tree.init(&app)!!;
    axes(&tree); wrapped(&tree); controls_and_publication(&tree);
    tree.close()!!; app.close()!!;
    io::printn("Item alignment checks passed: inherited/explicit row/column sizing, natural wrapped lines, constraints/overflow, control width and publication rollback");
}
