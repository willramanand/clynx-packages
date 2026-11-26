module responsive_checks;
import ui, ui::elements, gpui, std::io, libc;
alias el = module ui::elements;
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("RESPONSIVE CHECK FAILED: %s", message); libc::exit(1); }
}
fn void vertical(el::Tree* tree, float width, float wanted)
{
    tree.@frame({0, 0, width, 300}, el::box((el::Key)1, 0).column(0, 2); el::Frame f)
    {
        el::Node outer = f.add(f.root()!!, el::box((el::Key)2, 0).height(el::content()).column(0, 1))!!;
        el::Node row = f.add(outer, el::box((el::Key)2, 0).height(el::content()).row(5, 10).wrap(3))!!;
        (void)f.add(row, el::box((el::Key)2, 20).width(el::px(45)))!!;
        (void)f.add(row, el::box((el::Key)3, 10).width(el::px(45)))!!;
        (void)f.add(row, el::box((el::Key)4, 30).width(el::px(45)))!!;
        el::Node inner_tail = f.add(outer, el::box((el::Key)3, 10))!!;
        el::Node tail = f.add(f.root()!!, el::box((el::Key)3, 10).on_click((ui::Action)1).bg(ui::rgb(0xffffff)))!!;
        f.layout()!!;
        check(f.bounds(outer)!!.height == wanted + 11 && f.bounds(row)!!.height == wanted &&
            f.bounds(inner_tail)!!.y == wanted + 1 && f.bounds(tail)!!.y == wanted + 13,
            "Width-dependent wrapped height propagates through nonwrapping content ancestor before both sibling placements");
        f.prepaint()!!; f.paint()!!; f.commit()!!;
    }!!;
    check(tree.hit(1, wanted + 14)!!.action == (ui::Action)1 && tree.quads()!![0].y == wanted + 13,
        "Final reconciled geometry alone supplies committed hit and paint positions");
}
fn void horizontal(el::Tree* tree)
{
    tree.@frame({0, 0, 300, 100}, el::box((el::Key)1, 0).row(0, 2).align(el::Align.START); el::Frame f)
    {
        el::Node outer = f.add(f.root()!!, el::box((el::Key)2, 100).row(0, 1))!!;
        el::Node column = f.add(outer, el::box((el::Key)2, 100).column(0, 0).wrap(7))!!;
        (void)f.add(column, el::box((el::Key)2, 50).width(el::px(10)))!!;
        (void)f.add(column, el::box((el::Key)3, 50).width(el::px(20)))!!;
        (void)f.add(column, el::box((el::Key)4, 25).width(el::px(30)))!!;
        el::Node inner_tail = f.add(outer, el::box((el::Key)3, 10).width(el::px(10)))!!;
        el::Node tail = f.add(f.root()!!, el::box((el::Key)3, 10).width(el::px(10)))!!;
        f.layout()!!;
        check(f.bounds(outer)!!.width == 68 && f.bounds(column)!!.width == 57 && f.bounds(inner_tail)!!.x == 58 && f.bounds(tail)!!.x == 70,
            "Height-dependent wrapped width propagates through a nonwrapping row ancestor");
        f.prepaint()!!; f.paint()!!; f.commit()!!;
    }!!;
}
fn void deep(el::Tree* tree)
{
    tree.@frame({0, 0, 100, 30}, el::box((el::Key)1, 0).column(0, 0).scroll_y(); el::Frame f)
    {
        el::Node parent = f.root()!!;
        el::Node[12] ancestors;
        for (uint i = 0; i < ancestors.len; i++)
        {
            parent = f.add(parent, el::box((el::Key)2, 0).height(el::content()).column(0, 0))!!;
            ancestors[i] = parent;
        }
        el::Node row = f.add(parent, el::box((el::Key)2, 0).height(el::content()).row(0, 0).wrap(5))!!;
        (void)f.add(row, el::box((el::Key)2, 20).width(el::px(60)).bg(ui::rgb(0xffffff)))!!;
        (void)f.add(row, el::box((el::Key)3, 20).width(el::px(60)).bg(ui::rgb(0xffffff)))!!;
        f.layout()!!;
        foreach (ancestor : ancestors) check(f.bounds(ancestor)!!.height == 45, "Deep content ancestry receives the final wrapped natural height");
        f.prepaint()!!; f.paint()!!; f.commit()!!;
    }!!;
    el::Key[1] path = {(el::Key)1};
    check(tree.scroll_info(tree.find(path[..])!!)!!.limit == 15, "Root scroll range uses reconciled direct-child extent");
}
fn void allocated_is_not_intrinsic(el::Tree* tree)
{
    tree.@frame({0, 0, 100, 100}, el::box((el::Key)1, 0).column(0, 0); el::Frame f)
    {
        el::Node group = f.add(f.root()!!, el::box((el::Key)2, 0).height(el::content()).column(0, 0).grow())!!;
        el::Node child = f.add(group, el::box((el::Key)2, 0).height(el::percent(0.5f)))!!;
        el::Node tail = f.add(f.root()!!, el::box((el::Key)3, 20))!!;
        f.layout()!!;
        check(f.bounds(group)!!.height == 80 && f.bounds(child)!!.height == 40 && f.bounds(tail)!!.y == 80,
            "Reconciliation does not feed allocated growth or resolved percentages into intrinsic bases");
        f.prepaint()!!; f.paint()!!; f.commit()!!;
    }!!;
}
fn void run()
{
    gpui::App app; app.init()!!;
    el::Tree tree; tree.init(&app)!!;
    vertical(&tree, 110, 63); vertical(&tree, 210, 40); vertical(&tree, 110, 63);
    horizontal(&tree); deep(&tree); allocated_is_not_intrinsic(&tree);
    tree.close()!!; app.close()!!;
    io::printn("Responsive intrinsic checks passed: content ancestors, transposed axes, deep nesting, resize reconciliation, final hit/paint/scroll and grow/percent isolation");
}
