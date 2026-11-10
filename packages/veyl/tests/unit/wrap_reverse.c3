module wrap_reverse_checks;
import gpui, ui, ui::elements, input, std::io, std::math, libc;
alias el = module ui::elements;
const ROOT = (el::Key)1;
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("WRAP REVERSE CHECK FAILED: %s", message); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch err = #expression) return err == expected;
    return false;
}
fn el::Element container(bool row, bool main_reverse = false, float padding = 0, float gap = 0)
{
    el::Element result = el::box(ROOT,0);
    result = row ? result.row(padding,gap) : result.column(padding,gap);
    return result.reverse(main_reverse);
}
fn el::Element item(uint key, bool row, float main, float cross)
{
    return el::box((el::Key)key,row ? cross : main).width(el::px(row ? main : cross));
}
fn float main_position(ui::Rect rect, bool row) => row ? rect.x : rect.y;
fn float cross_position(ui::Rect rect, bool row) => row ? rect.y : rect.x;
fn void axes(el::Tree* tree)
{
    for (uint direction=0;direction<2;direction++)
    {
        bool row = direction == 0;
        for (uint reverse=0;reverse<2;reverse++)
        {
            tree.@frame({10,20,140,140},container(row,reverse != 0,10,10).wrap_reverse(5).align(el::Align.FLEX_START); el::Frame frame)
            {
                el::Node a=frame.add(frame.root()!!,item(2,row,70,30))!!;
                el::Node b=frame.add(frame.root()!!,item(3,row,40,10))!!;
                el::Node c=frame.add(frame.root()!!,item(4,row,70,20))!!;
                frame.layout()!!;
                float start = row ? 20 : 30;
                float first_line = row ? 120 : 110;
                check(main_position(frame.bounds(a)!!,row) == start+(reverse ? 50 : 0) && main_position(frame.bounds(b)!!,row) == start+(reverse ? 0 : 80), "Line membership and main direction remain independent of reversed wrap");
                check(cross_position(frame.bounds(a)!!,row) == first_line && cross_position(frame.bounds(b)!!,row) == first_line+20 && cross_position(frame.bounds(c)!!,row) == first_line-25, "First line anchors at padded cross end and later lines progress toward cross start");
                frame.prepaint()!!; frame.paint()!!; frame.commit()!!;
            }!!;
        }
    }
    el::Element value=container(true).wrap_reverse(4).wrap(2);
    check(value.wraps && !value.wrap_reverses && value.line_gap == 2, "Normal wrap explicitly restores forward cross direction");
    value=value.wrap_reverse(3).no_wrap();
    check(!value.wraps && !value.wrap_reverses && value.line_gap == 0, "No-wrap explicitly clears line mode and line gap");
}
fn void alignment(el::Tree* tree)
{
    float[6] positions={90,70,80,90,90,70};
    for (uint direction=0;direction<2;direction++)
    {
        bool row=direction == 0;
        for (uint mode=0;mode<6;mode++)
        {
            tree.@frame({0,0,100,100},container(row).wrap_reverse().align((el::Align)mode); el::Frame frame)
            {
                el::Node small=frame.add(frame.root()!!,item(2,row,20,10))!!;
                (void)frame.add(frame.root()!!,item(3,row,20,30))!!;
                el::Node physical=frame.add(frame.root()!!,item(4,row,20,10).align_self(el::Align.START))!!;
                el::Node flex=frame.add(frame.root()!!,item(5,row,20,10).align_self(el::Align.FLEX_START))!!;
                frame.layout()!!;
                check(cross_position(frame.bounds(small)!!,row) == positions[mode], "Physical start/end, flex-relative start/end, center and stretch fallback remain distinct on reversed cross axis");
                check(cross_position(frame.bounds(physical)!!,row) == 70 && cross_position(frame.bounds(flex)!!,row) == 90, "Per-item alignment overrides inherited reversed cross alignment");
                frame.prepaint()!!; frame.paint()!!; frame.commit()!!;
            }!!;
        }
        tree.@frame({0,0,100,100},container(row).wrap_reverse().align(el::Align.START); el::Frame frame)
        {
            (void)frame.add(frame.root()!!,item(2,row,20,30))!!;
            el::Element capped=item(3,row,20,0).align_self(el::Align.STRETCH);
            if (row) { capped=capped.height(el::content().between(0,10)); }
            else { capped=capped.width(el::content().between(0,10)); }
            el::Node small=frame.add(frame.root()!!,capped)!!;
            frame.layout()!!;
            check(cross_position(frame.bounds(small)!!,row) == 90 && (row ? frame.bounds(small)!!.height : frame.bounds(small)!!.width) == 10, "Constrained content stretch falls back to reversed flex start after max clamp");
            frame.prepaint()!!; frame.paint()!!; frame.commit()!!;
        }!!;
        tree.@frame({0,0,100,100},container(row).align(el::Align.FLEX_END); el::Frame frame)
        {
            el::Node small=frame.add(frame.root()!!,item(2,row,20,10))!!;
            frame.layout()!!;
            check(cross_position(frame.bounds(small)!!,row) == 90, "Flex-relative alignment follows ordinary cross direction without wrapping");
            frame.prepaint()!!; frame.paint()!!; frame.commit()!!;
        }!!;
    }
}
fn void sizing_and_positions(el::Tree* tree)
{
    tree.@frame({0,0,100,100},container(true).wrap_reverse(5); el::Frame frame)
    {
        el::Node a=frame.add(frame.root()!!,item(2,true,40,20).grow())!!;
        el::Node b=frame.add(frame.root()!!,item(3,true,40,30).grow())!!;
        el::Node c=frame.add(frame.root()!!,item(4,true,70,10).grow())!!;
        frame.layout()!!;
        check(frame.bounds(a)!!.width == 50 && frame.bounds(b)!!.width == 50 && frame.bounds(a)!!.y == 80 && frame.bounds(c)!!.width == 100 && frame.bounds(c)!!.y == 55, "Per-line flex distribution completes before reverse-cross placement and fixed-size stretch fallback");
        frame.prepaint()!!; frame.paint()!!; frame.commit()!!;
    }!!;
    tree.@frame({0,0,100,100},el::box(ROOT,0).column(0,0); el::Frame frame)
    {
        el::Node group=frame.add(frame.root()!!,el::box((el::Key)2,0).height(el::content()).width(el::px(100)).row_reverse(0,5).wrap_reverse(5).align(el::Align.START))!!;
        el::Node a=frame.add(group,item(3,true,60,20))!!;
        (void)frame.add(group,item(4,true,30,30))!!;
        el::Node c=frame.add(group,item(5,true,60,10))!!;
        el::Node next=frame.add(frame.root()!!,el::box((el::Key)6,10))!!;
        frame.layout()!!;
        check(frame.bounds(group)!!.height == 45 && frame.bounds(next)!!.y == 45 && frame.bounds(a)!!.x == 40 && frame.bounds(a)!!.y == 15 && frame.bounds(c)!!.y == 0, "Nested responsive intrinsic height remains natural with both main and cross reversed");
        frame.prepaint()!!; frame.paint()!!; frame.commit()!!;
    }!!;
    tree.@frame({0,0,100,100},container(true,false,10).wrap_reverse(5).align(el::Align.START); el::Frame frame)
    {
        el::Node a=frame.add(frame.root()!!,item(2,true,60,20).top(el::px(5)))!!;
        el::Node overlay=frame.add(frame.root()!!,item(3,true,20,10).absolute().left(el::px(0)).top(el::px(0)))!!;
        el::Node b=frame.add(frame.root()!!,item(4,true,60,10))!!;
        frame.layout()!!;
        check(frame.bounds(a)!!.y == 75 && frame.bounds(b)!!.y == 55 && frame.bounds(overlay)!!.x == 10 && frame.bounds(overlay)!!.y == 10, "Relative cross offsets follow placement; absolute child remains at physical inset and outside line planning");
        frame.prepaint()!!; frame.paint()!!; frame.commit()!!;
    }!!;
    tree.@frame({0,0,200,100},el::box(ROOT,0).row(0,0); el::Frame frame)
    {
        el::Node group=frame.add(frame.root()!!,el::box((el::Key)2,100).width(el::content()).column_reverse(0,0).wrap_reverse(5))!!;
        el::Node a=frame.add(group,item(3,false,60,20))!!;
        (void)frame.add(group,item(4,false,60,20))!!;
        el::Node c=frame.add(group,item(5,false,60,20))!!;
        el::Node next=frame.add(frame.root()!!,item(6,true,10,100))!!;
        frame.layout()!!;
        check(frame.bounds(group)!!.width == 70 && frame.bounds(next)!!.x == 70 && frame.bounds(a)!!.x == 50 && frame.bounds(c)!!.x == 0 && frame.bounds(a)!!.y == 40, "Transposed intrinsic width propagates from reverse-wrapped columns with independent main reversal");
        frame.prepaint()!!; frame.paint()!!; frame.commit()!!;
    }!!;
    tree.@frame({0,0,100,100},el::box(ROOT,0).column(0,0); el::Frame frame)
    {
        el::Node group=frame.add(frame.root()!!,el::box((el::Key)2,0).height(el::content().between(0,40)).width(el::px(100)).row(0,0).wrap_reverse().scroll_y())!!;
        for (uint i=0;i<3;i++) (void)frame.add(group,item(i+3,true,100,20))!!;
        el::Node next=frame.add(frame.root()!!,el::box((el::Key)6,10))!!;
        frame.layout()!!;
        check(frame.bounds(group)!!.height == 40 && frame.bounds(next)!!.y == 40, "Wrapped intrinsic cross size honors maximum without displacing later siblings by overflow");
        frame.prepaint()!!; frame.paint()!!; frame.commit()!!;
    }!!;
    el::Key[2] group_path={ROOT,(el::Key)2};
    check(tree.scroll_info(tree.find(group_path[..])!!)!!.minimum == -20, "Constrained content wrapper publishes only its actual leading overflow");
}
fn void? order_frame(el::Tree* tree, bool reversed=true, bool commit=true)
{
    el::Element root=container(true).align(el::Align.START);
    root=reversed ? root.wrap_reverse(5) : root.wrap(5);
    tree.@frame({0,0,100,100},root; el::Frame frame)
    {
        (void)frame.add(frame.root()!,item(2,true,60,30).bg(ui::rgb(0xff0000)).on_click((ui::Action)1))!;
        (void)frame.add(frame.root()!,item(3,true,60,20).bg(ui::rgb(0x00ff00)).on_click((ui::Action)2))!;
        frame.layout()!; frame.prepaint()!; frame.paint()!; if (commit) frame.commit()!;
    }!;
}
fn void publication(el::Tree* tree)
{
    order_frame(tree)!!;
    el::Key[2] first_path={ROOT,(el::Key)2}; el::Key[2] second_path={ROOT,(el::Key)3};
    el::ElementId first=tree.find(first_path[..])!!;
    check(tree.quads()!![0].r == 1 && tree.quads()!![0].y == 70 && tree.quads()!![1].g == 1 && tree.quads()!![1].y == 45 && tree.hit(5,75)!!.action == (ui::Action)1 && tree.hit(5,50)!!.action == (ui::Action)2, "Reverse line placement shares committed paint and hit geometry without changing declaration paint order");
    (void)tree.key(input::Key.TAB,true)!!; check(tree.focused()!!.equals(first), "First declared bottom line remains first focus entry");
    (void)tree.key(input::Key.TAB,true)!!; check(tree.focused()!!.equals(tree.find(second_path[..])!!), "Tab proceeds in declaration order toward the earlier visual line");
    tree.focus(first)!!; order_frame(tree,false,false)!!;
    check(tree.find(first_path[..])!!.equals(first) && tree.focused()!!.equals(first) && tree.quads()!![0].y == 70 && tree.hit(5,75)!!.action == (ui::Action)1, "Aborted wrap direction change retains committed identity/focus/paint/hits");
    order_frame(tree,false)!!;
    check(tree.find(first_path[..])!!.equals(first) && tree.focused()!!.equals(first) && tree.quads()!![0].y == 0 && tree.hit(5,5)!!.action == (ui::Action)1, "Committed wrap direction change preserves identity/focus and changes output");
    tree.@frame({0,0,100,100},container(true); el::Frame frame)
    {
        el::Element invalid=container(true); invalid.wrap_reverses=true;
        check(@fault_is(frame.add(frame.root()!!,invalid),el::INVALID_ELEMENT), "Forged reverse-wrap flag without wrapping rejects");
        check(@fault_is(frame.add(frame.root()!!,el::box((el::Key)4,10).wrap_reverse()),el::INVALID_ELEMENT), "Noncontainer wrap-reverse rejects");
        check(@fault_is(frame.add(frame.root()!!,container(true).wrap_reverse(-1)),el::INVALID_ELEMENT), "Negative reverse line gap rejects");
    }!!;
    tree.@frame({0,0,100,1},container(true).wrap_reverse(math::FLOAT_MAX); el::Frame frame)
    {
        for (uint i=0;i<3;i++) (void)frame.add(frame.root()!!,item(i+2,true,100,1))!!;
        check(@fault_is(frame.layout(),el::INVALID_ELEMENT), "Reverse cross geometry overflow fails before publication");
    }!!;
    check(tree.find(first_path[..])!!.equals(first) && tree.focused()!!.equals(first) && tree.quads()!![0].y == 0 && tree.hit(5,5)!!.action == (ui::Action)1, "Malformed and overflowing reverse-wrap frames preserve prior commit");
}
fn void? scroll_frame(el::Tree* tree, uint count=6, uint mode=0, bool commit=true)
{
    el::Element root=container(true).scroll_y();
    if (!mode) { root=root.wrap_reverse(); }
    else if (mode == 1) { root=root.wrap(); }
    else { root=root.wrap_reverse().no_wrap(); }
    tree.@frame({0,0,100,60},root; el::Frame frame)
    {
        for (uint i=0;i<count;i++) (void)frame.add(frame.root()!,item(i+2,true,60,20).bg(ui::rgb(0x112233)).on_click((ui::Action)(i+1)))!;
        frame.layout()!; frame.prepaint()!; frame.paint()!; if (commit) frame.commit()!;
    }!;
}
fn void scrolling(el::Tree* tree)
{
    scroll_frame(tree)!!; el::Key[1] path={ROOT}; el::ElementId root=tree.find(path[..])!!;
    check(tree.scroll_info(root)!!.minimum == -60 && tree.scroll_info(root)!!.limit == 0 && tree.hit(5,1)!!.action == (ui::Action)3, "Row reverse wrapping measures leading vertical range at initial zero offset");
    el::ScrollResult moved=tree.scroll(5,1,-25)!!;
    check(moved.consumed == -25 && !moved.remaining && @fault_is(tree.hit(5,1),el::STALE_LAYOUT), "Reverse-wrap scroll uses physical signed distance and blocks stale hits");
    scroll_frame(tree)!!;
    check(tree.scroll_info(root)!!.offset == -25 && tree.hit(5,1)!!.action == (ui::Action)5 && tree.hit(5,1)!!.bounds.height == 5, "Keyed signed offset and exact clipped hit survive rebuild");
    moved=tree.scroll(5,1,-1000)!!; check(moved.consumed == -35 && moved.remaining == -965, "Reverse-wrap leading clamp retains same-sign residual"); scroll_frame(tree)!!;
    check(tree.hit(5,1)!!.action == (ui::Action)6, "Last leading line is reachable");
    scroll_frame(tree,2,0,false)!!;
    check(tree.scroll_info(root)!!.minimum == -60 && tree.scroll_info(root)!!.offset == -60, "Aborted reverse-wrap shrink preserves signed range");
    scroll_frame(tree,2)!!;
    check(!tree.scroll_info(root)!!.minimum && !tree.scroll_info(root)!!.offset, "Committed reverse-wrap shrink clamps signed offset");
    scroll_frame(tree)!!; (void)tree.scroll(5,1,-20)!!; scroll_frame(tree)!!;
    scroll_frame(tree,6,1)!!;
    check(!tree.scroll_info(root)!!.minimum && !tree.scroll_info(root)!!.offset && tree.scroll_info(root)!!.limit == 60, "Switching normal wrap clamps negative offset into ordinary range");
    scroll_frame(tree,6,2)!!;
    check(!tree.scroll_info(root)!!.minimum && !tree.scroll_info(root)!!.limit, "Explicit no-wrap removes cross overflow and negative range");
}
fn void? nested_frame(el::Tree* tree)
{
    tree.@frame({0,0,100,80},el::box(ROOT,0).column(0,0).scroll_y(); el::Frame frame)
    {
        el::Node inner=frame.add(frame.root()!,el::box((el::Key)2,60).row(0,0).wrap_reverse().scroll_y())!;
        for (uint i=0;i<5;i++) (void)frame.add(inner,item(i+3,true,100,20).bg(ui::rgb(0x112233)))!;
        (void)frame.add(frame.root()!,el::box((el::Key)9,60))!;
        frame.finish()!;
    }!;
}
fn void nested_scrolling(el::Tree* tree)
{
    nested_frame(tree)!!;
    (void)tree.scroll(5,70,20)!!; nested_frame(tree)!!;
    el::ScrollResult moved=tree.scroll(5,5,-100)!!;
    check(moved.consumed == -60 && moved.remaining == -40, "Reverse-wrapped inner consumes leading distance before same-sign residual reaches forward ancestor");
    nested_frame(tree)!!; moved=tree.scroll(5,5,100)!!;
    check(moved.consumed == 80 && moved.remaining == 20, "Positive residual returns reverse-wrapped inner to zero then advances forward ancestor");
    nested_frame(tree)!!;
}
fn void run()
{
    gpui::App app; app.init()!!; el::Tree tree; tree.init(&app)!!;
    axes(&tree); alignment(&tree); sizing_and_positions(&tree); publication(&tree); scrolling(&tree); nested_scrolling(&tree);
    tree.close()!!; app.close()!!;
    io::printn("Wrap reverse V98 checks passed: independent axes, physical/flex cross alignment, stretch/flex/intrinsic/position, source-order focus/paint/hits, signed scroll and rollback");
}
