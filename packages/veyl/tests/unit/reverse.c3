module reverse_checks;
import gpui, ui, ui::elements, input, std::io, std::math, libc;
alias el = module ui::elements;
const ROOT = (el::Key)1;
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("REVERSE CHECK FAILED: %s", message); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch err = #expression) return err == expected;
    return false;
}
fn el::Element axis(bool row, float padding = 0, float gap = 0)
{
    el::Element result = el::box(ROOT, 0);
    return row ? result.row_reverse(padding, gap) : result.column_reverse(padding, gap);
}
fn el::Element item(uint key, bool row, float main, float cross)
{
    return el::box((el::Key)key, row ? cross : main).width(el::px(row ? main : cross));
}
fn float main_position(ui::Rect rect, bool row) => row ? rect.x : rect.y;
fn float cross_position(ui::Rect rect, bool row) => row ? rect.y : rect.x;
fn float main_size(ui::Rect rect, bool row) => row ? rect.width : rect.height;
fn void axes(el::Tree* tree)
{
    for (uint direction = 0; direction < 2; direction++)
    {
        bool row = direction == 0;
        float[4] first = row ? {140,100,60,140} : {110,90,70,110};
        float[4] second = row ? {100,60,20,20} : {70,50,30,30};
        for (uint mode = 0; mode < 4; mode++)
        {
            tree.@frame({10,20,160,120}, axis(row,10,10).justify((el::Justify)mode).align(el::Align.CENTER); el::Frame frame)
            {
                el::Node a = frame.add(frame.root()!!, item(2,row,20,10))!!;
                el::Node b = frame.add(frame.root()!!, item(3,row,30,20))!!;
                frame.layout()!!;
                check(main_position(frame.bounds(a)!!,row) == first[mode] && main_position(frame.bounds(b)!!,row) == second[mode], "Both reverse axes preserve flow-relative start/center/end/space-between and padding/gaps");
                check(cross_position(frame.bounds(a)!!,row) == (row ? 75 : 85) && cross_position(frame.bounds(b)!!,row) == (row ? 70 : 80), "Reverse main direction leaves cross alignment unchanged");
                frame.prepaint()!!; frame.paint()!!; frame.commit()!!;
            }!!;
        }
    }
    check(!el::box(ROOT,0).row_reverse(0,0).row(0,0).reverses && !el::box(ROOT,0).column_reverse(0,0).reverse(false).reverses, "Ordinary direction selection and explicit reverse(false) restore forward placement");
}
fn void sizing(el::Tree* tree)
{
    for (uint direction = 0; direction < 2; direction++)
    {
        bool row = direction == 0;
        for (uint mode = 0; mode < 3; mode++)
        {
            tree.@frame({0,0,100,100}, axis(row,0,10); el::Frame frame)
            {
                el::Element first = item(2,row,mode == 0 ? 80 : 10,10);
                el::Element second = item(3,row,mode == 0 ? 80 : 10,10);
                if (!mode) { first = first.shrink(); second = second.shrink(); }
                else { first = first.grow(); second = second.grow(3); }
                if (mode == 2)
                {
                    if (row) { first = first.width(el::px(10).between(0,20)); }
                    else { first = first.height(el::px(10).between(0,20)); }
                }
                el::Node a = frame.add(frame.root()!!,first)!!;
                el::Node b = frame.add(frame.root()!!,second)!!;
                frame.layout()!!;
                float a_size = mode == 0 ? 45 : mode == 1 ? 27.5 : 20;
                float b_size = mode == 0 ? 45 : mode == 1 ? 62.5 : 70;
                check(main_size(frame.bounds(a)!!,row) == a_size && main_size(frame.bounds(b)!!,row) == b_size && main_position(frame.bounds(a)!!,row) == 100-a_size && main_position(frame.bounds(b)!!,row) == 0, "Reverse placement uses completed grow/shrink distribution and constrained freezing");
                frame.prepaint()!!; frame.paint()!!; frame.commit()!!;
            }!!;
        }
        tree.@frame({0,0,100,100},axis(row); el::Frame frame)
        {
            el::Element first = item(2,row,0,10);
            if (row) { first = first.width(el::percent(0.5)); }
            else { first = first.height(el::percent(0.5)); }
            el::Node a = frame.add(frame.root()!!,first)!!;
            el::Node b = frame.add(frame.root()!!,item(3,row,70,10))!!;
            frame.layout()!!;
            check(main_size(frame.bounds(a)!!,row) == 50 && main_position(frame.bounds(a)!!,row) == 50 && main_position(frame.bounds(b)!!,row) == -20, "Percent basis resolves before reverse placement; unshrunk overflow extends before origin");
            frame.prepaint()!!; frame.paint()!!; frame.commit()!!;
        }!!;
    }
}
fn void wrapped_and_nested(el::Tree* tree)
{
    for (uint direction = 0; direction < 2; direction++)
    {
        bool row = direction == 0;
        tree.@frame({0,0,100,100},axis(row,0,5).wrap(5).align(el::Align.START); el::Frame frame)
        {
            el::Node a = frame.add(frame.root()!!,item(2,row,60,20))!!;
            el::Node b = frame.add(frame.root()!!,item(3,row,30,10))!!;
            el::Node c = frame.add(frame.root()!!,item(4,row,60,30))!!;
            frame.layout()!!;
            check(main_position(frame.bounds(a)!!,row) == 40 && main_position(frame.bounds(b)!!,row) == 5 && main_position(frame.bounds(c)!!,row) == 40 && cross_position(frame.bounds(c)!!,row) == 25, "Wrap forms source-order lines and reverses only placement within each line");
            frame.prepaint()!!; frame.paint()!!; frame.commit()!!;
        }!!;
    }
    tree.@frame({0,0,100,100},el::box(ROOT,0).column(0,0); el::Frame frame)
    {
        el::Node group = frame.add(frame.root()!!,el::box((el::Key)2,0).height(el::content()).width(el::px(100)).row_reverse(0,5).wrap(5))!!;
        el::Node a = frame.add(group,item(3,true,60,20))!!;
        (void)frame.add(group,item(4,true,30,30))!!;
        el::Node c = frame.add(group,item(5,true,60,10))!!;
        el::Node next = frame.add(frame.root()!!,el::box((el::Key)6,10))!!;
        frame.layout()!!;
        check(frame.bounds(group)!!.height == 45 && frame.bounds(next)!!.y == 45 && frame.bounds(a)!!.x == 40 && frame.bounds(c)!!.y == 35, "Responsive intrinsic wrap extent propagates through a reversed content-sized group");
        frame.prepaint()!!; frame.paint()!!; frame.commit()!!;
    }!!;
    tree.@frame({0,0,100,80},el::box(ROOT,0).row_reverse(10,10); el::Frame frame)
    {
        el::Node a = frame.add(frame.root()!!,item(2,true,20,10).left(el::px(5)))!!;
        el::Node overlay = frame.add(frame.root()!!,item(3,true,20,10).absolute().left(el::px(0)).top(el::px(0)))!!;
        el::Node b = frame.add(frame.root()!!,item(4,true,20,10))!!;
        frame.layout()!!;
        check(frame.bounds(a)!!.x == 75 && frame.bounds(b)!!.x == 40 && frame.bounds(overlay)!!.x == 10 && frame.bounds(overlay)!!.y == 10, "Relative offset follows reverse flow; absolute children retain physical insets and occupy no gap");
        frame.prepaint()!!; frame.paint()!!; frame.commit()!!;
    }!!;
}
fn void? build_order(el::Tree* tree, bool reverse = true, bool commit = true)
{
    tree.@frame({0,0,100,60},el::box(ROOT,0).row(0,0).reverse(reverse).align(el::Align.START); el::Frame frame)
    {
        (void)frame.add(frame.root()!,item(2,true,60,20).left(el::px(-30)).bg(ui::rgb(0xff0000)).on_click((ui::Action)1))!;
        (void)frame.add(frame.root()!,item(3,true,60,20).bg(ui::rgb(0x00ff00)).on_click((ui::Action)2))!;
        frame.layout()!; frame.prepaint()!; frame.paint()!; if (commit) frame.commit()!;
    }!;
}
fn void publication_and_order(el::Tree* tree)
{
    build_order(tree)!!;
    el::Key[2] path = {ROOT,(el::Key)2}; el::ElementId first = tree.find(path[..])!!;
    check(tree.quads()!![0].r == 1 && tree.quads()!![0].x == 10 && tree.quads()!![1].g == 1 && tree.quads()!![1].x == 0 && tree.hit(20,5)!!.action == (ui::Action)2, "Declaration paint order and topmost overlap hits are preserved despite reversed flow");
    (void)tree.key(input::Key.TAB,true)!!; check(tree.focused()!!.equals(first), "First declared target remains first focus target");
    (void)tree.key(input::Key.TAB,true)!!; check(tree.hit(20,5)!!.id.equals(tree.focused()!!), "Next declared target remains next focus target");
    tree.focus(first)!!;
    build_order(tree,false,false)!!;
    check(tree.find(path[..])!!.equals(first) && tree.focused()!!.equals(first) && tree.hit(20,5)!!.action == (ui::Action)2 && tree.quads()!![0].x == 10, "Aborted direction change preserves identities, focus, hits and paint");
    build_order(tree,false)!!;
    check(tree.find(path[..])!!.equals(first) && tree.focused()!!.equals(first) && tree.hit(20,5)!!.action == (ui::Action)1, "Committed direction change preserves identity/focus and publishes final hit geometry");
    sz count = tree.quads()!!.len;
    tree.@frame({0,0,100,60},el::box(ROOT,0).column(0,0); el::Frame frame)
    {
        check(@fault_is(frame.add(frame.root()!!,el::box((el::Key)4,10).reverse()),el::INVALID_ELEMENT), "Reverse flag on noncontainer rejects during admission");
    }!!;
    check(tree.quads()!!.len == count && tree.find(path[..])!!.equals(first), "Invalid reverse description cannot publish state");
    tree.@frame({0,0,100,1},el::box(ROOT,0).column_reverse(0,0).scroll_y(); el::Frame frame)
    {
        (void)frame.add(frame.root()!!,el::box((el::Key)4,math::FLOAT_MAX).top(el::px(-math::FLOAT_MAX)))!!;
        check(@fault_is(frame.layout(),el::INVALID_ELEMENT), "Reverse position overflow rejects after resolved sizing before publication");
    }!!;
    check(tree.quads()!!.len == count && tree.find(path[..])!!.equals(first) && tree.focused()!!.equals(first) && tree.hit(20,5)!!.action == (ui::Action)1, "Failed reverse geometry preserves prior committed output/identity/focus/hits");
}
fn void? build_scroll(el::Tree* tree, uint count = 6, bool reverse = true, bool commit = true)
{
    tree.@frame({0,0,100,60},el::box(ROOT,0).column(0,0).reverse(reverse).scroll_y(); el::Frame frame)
    {
        for (uint i=0;i<count;i++) (void)frame.add(frame.root()!,el::box((el::Key)(i+2),20).bg(ui::rgb(0x112233)).on_click((ui::Action)(i+1)))!;
        frame.layout()!; frame.prepaint()!; frame.paint()!; if (commit) frame.commit()!;
    }!;
}
fn void signed_scroll(el::Tree* tree)
{
    build_scroll(tree)!!;
    el::Key[1] path={ROOT}; el::ElementId root = tree.find(path[..])!!;
    el::ScrollInfo info = tree.scroll_info(root)!!;
    check(info.minimum == -60 && info.limit == 0 && info.offset == 0 && tree.hit(1,1)!!.action == (ui::Action)3, "Reversed column begins at main start with signed leading overflow range");
    el::ScrollResult moved = tree.scroll(1,1,-25)!!;
    check(moved.consumed == -25 && !moved.remaining && @fault_is(tree.hit(1,1),el::STALE_LAYOUT), "Negative physical delta reveals leading content and invalidates old hit map");
    build_scroll(tree)!!;
    check(tree.scroll_info(root)!!.offset == -25 && tree.hit(1,1)!!.action == (ui::Action)5 && tree.hit(1,1)!!.bounds.height == 5, "Signed offset survives keyed rebuild and shares exact clip with hits");
    moved=tree.scroll(1,1,-1000)!!;
    check(moved.consumed == -35 && moved.remaining == -965, "Leading clamp preserves negative residual"); build_scroll(tree)!!;
    check(tree.hit(1,1)!!.action == (ui::Action)6, "Full reverse extent is reachable");
    moved=tree.scroll(1,1,1000)!!;
    check(moved.consumed == 60 && moved.remaining == 940, "Returning to zero preserves positive residual"); build_scroll(tree)!!;
    (void)tree.scroll(1,1,-30)!!; build_scroll(tree)!!;
    build_scroll(tree,2,true,false)!!;
    check(tree.scroll_info(root)!!.minimum == -60 && tree.scroll_info(root)!!.offset == -30, "Aborted shrink preserves signed range and offset");
    build_scroll(tree,2)!!;
    check(tree.scroll_info(root)!!.minimum == 0 && tree.scroll_info(root)!!.offset == 0, "Committed shrink clamps negative offset transactionally");
    build_scroll(tree)!!; (void)tree.scroll(1,1,-20)!!; build_scroll(tree)!!;
    build_scroll(tree,6,false)!!;
    check(tree.scroll_info(root)!!.minimum == 0 && tree.scroll_info(root)!!.offset == 0 && tree.scroll_info(root)!!.limit == 60 && tree.hit(1,1)!!.action == (ui::Action)1, "Switching forward clamps negative offset into ordinary range");
}
fn void? nested_scroll(el::Tree* tree)
{
    tree.@frame({0,0,100,80},el::box(ROOT,0).column(0,0).scroll_y(); el::Frame frame)
    {
        el::Node inner=frame.add(frame.root()!,el::box((el::Key)2,60).column_reverse(0,0).scroll_y())!;
        for (uint i=0;i<5;i++) (void)frame.add(inner,el::box((el::Key)(i+3),20).bg(ui::rgb(0x334455)))!;
        (void)frame.add(frame.root()!,el::box((el::Key)9,60))!;
        frame.finish()!;
    }!;
}
fn void nested_residual(el::Tree* tree)
{
    nested_scroll(tree)!!;
    (void)tree.scroll(5,70,20)!!; nested_scroll(tree)!!;
    el::ScrollResult moved=tree.scroll(5,5,-100)!!;
    check(moved.consumed == -60 && moved.remaining == -40, "Reversed inner consumes negative distance before forward ancestor consumes same-sign residual");
    nested_scroll(tree)!!;
    moved=tree.scroll(5,5,100)!!;
    check(moved.consumed == 80 && moved.remaining == 20, "Positive residual returns reversed inner to zero then advances forward ancestor"); nested_scroll(tree)!!;
}
fn void run()
{
    gpui::App app; app.init()!!; el::Tree tree; tree.init(&app)!!;
    axes(&tree); sizing(&tree); wrapped_and_nested(&tree); publication_and_order(&tree); signed_scroll(&tree);
    // Use a fresh identity so nested fixture does not inherit the previous root
    // offset. Key retention itself is covered above.
    tree.close()!!;
    el::Tree nested; nested.init(&app)!!; nested_residual(&nested);
    nested.close()!!; app.close()!!;
    io::printn("Reverse flex V97 checks passed: both axes/justification, flex/wrap/intrinsic/position, source-order paint/focus/hits, signed scroll/clamps/residual and rollback");
}
