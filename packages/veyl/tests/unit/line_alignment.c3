module line_alignment_checks;
import gpui, ui, ui::elements, input, std::io, std::math, libc;
alias el = module ui::elements;
const ROOT = (el::Key)1;
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("LINE ALIGNMENT CHECK FAILED: %s", message); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch err = #expression) return err == expected;
    return false;
}
fn el::Element container(bool row, bool reverse=false, bool main_reverse=false)
{
    el::Element value=el::box(ROOT,0);
    value=row ? value.row(0,0) : value.column(0,0);
    value=value.reverse(main_reverse).align(el::Align.START);
    return reverse ? value.wrap_reverse(10) : value.wrap(10);
}
fn el::Element item(uint key, bool row, float main, float cross)
{
    return el::box((el::Key)key,row ? cross : main).width(el::px(row ? main : cross));
}
fn float cross_position(ui::Rect rect, bool row) => row ? rect.y : rect.x;
fn float main_position(ui::Rect rect, bool row) => row ? rect.x : rect.y;
fn void distribution(el::Tree* tree)
{
    float[9] forward_a={0,60,30,0,0,15,20,0,60};
    float[9] forward_b={30,90,60,60,90,75,70,30,90};
    float[9] reverse_a={80,20,50,50,80,65,60,20,80};
    float[9] reverse_b={60,0,30,0,0,15,20,0,60};
    for (uint direction=0;direction<2;direction++)
    {
        bool row=direction == 0;
        for (uint reversal=0;reversal<4;reversal++)
        {
            bool reverse_cross=(reversal & 1) != 0;
            bool reverse_main=(reversal & 2) != 0;
            for (uint mode=0;mode<9;mode++)
            {
                tree.@frame({0,0,100,100},container(row,reverse_cross,reverse_main).align_content((el::LineAlign)mode); el::Frame frame)
                {
                    el::Node a=frame.add(frame.root()!!,item(2,row,60,20))!!;
                    el::Node b=frame.add(frame.root()!!,item(3,row,60,10))!!;
                    frame.layout()!!;
                    check(cross_position(frame.bounds(a)!!,row) == (reverse_cross ? reverse_a[mode] : forward_a[mode]) && cross_position(frame.bounds(b)!!,row) == (reverse_cross ? reverse_b[mode] : forward_b[mode]), "All nine line distributions use natural extents/gaps and physical versus flex edges on both axes");
                    check(main_position(frame.bounds(a)!!,row) == (reverse_main ? 40 : 0) && main_position(frame.bounds(b)!!,row) == (reverse_main ? 40 : 0), "Line distribution cannot change independent main direction or line membership");
                    frame.prepaint()!!; frame.paint()!!; frame.commit()!!;
                }!!;
            }
        }
    }
}
fn void edge_cases(el::Tree* tree)
{
    float[9] forward={0,80,40,0,0,40,40,0,80};
    float[9] overflow_forward={70,40,55,70,70,70,70,70,40};
    float[9] overflow_reverse={-30,0,-15,0,0,0,0,0,-30};
    float[9] reverse={80,0,40,0,80,40,40,0,80};
    for (uint mode=0;mode<9;mode++)
    {
        for (uint direction=0;direction<2;direction++)
        {
            bool reversed=direction != 0;
            tree.@frame({0,0,100,100},container(true,reversed).align_content((el::LineAlign)mode); el::Frame frame)
            {
                el::Node a=frame.add(frame.root()!!,item(2,true,60,20))!!;
                frame.layout()!!;
                check(frame.bounds(a)!!.y == (reversed ? reverse[mode] : forward[mode]) && frame.bounds(a)!!.height == 20, "Single wrapped line has deterministic edge/center/space/stretch behavior without resizing explicit item");
                frame.prepaint()!!; frame.paint()!!; frame.commit()!!;
            }!!;
            tree.@frame({0,0,100,100},container(true,reversed).align_content((el::LineAlign)mode); el::Frame frame)
            {
                (void)frame.add(frame.root()!!,item(2,true,60,60))!!;
                el::Node b=frame.add(frame.root()!!,item(3,true,60,60))!!;
                frame.layout()!!;
                if (frame.bounds(b)!!.y != (reversed ? overflow_reverse[mode] : overflow_forward[mode])) io::eprintfn("Overflow line mode=%d reversed=%s y=%f",mode,reversed,frame.bounds(b)!!.y);
                check(frame.bounds(b)!!.y == (reversed ? overflow_reverse[mode] : overflow_forward[mode]), "Native overflow alignment uses negative free space and spacing fallback");
                frame.prepaint()!!; frame.paint()!!; frame.commit()!!;
            }!!;
        }
        tree.@frame({0,0,100,100},container(true).align_content((el::LineAlign)mode); el::Frame frame) { frame.finish()!!; }!!;
        tree.@frame({0,0,100,100},container(true).no_wrap().align_content((el::LineAlign)mode); el::Frame frame)
        {
            el::Node a=frame.add(frame.root()!!,item(2,true,60,20))!!;
            frame.layout()!!;
            check(frame.bounds(a)!!.y == 0 && frame.bounds(a)!!.height == 20, "No-wrap ignores wrapped-line distribution");
            frame.prepaint()!!; frame.paint()!!; frame.commit()!!;
        }!!;
    }
}
fn void stretch_and_intrinsic(el::Tree* tree)
{
    for (uint direction=0;direction<2;direction++)
    {
        bool reversed=direction != 0;
        tree.@frame({0,0,100,100},container(true,reversed).align_content(el::LineAlign.STRETCH); el::Frame frame)
        {
            el::Node fixed=frame.add(frame.root()!!,item(2,true,40,20))!!;
            el::Node capped=frame.add(frame.root()!!,item(3,true,40,0).height(el::content().between(0,30)).align_self(el::Align.STRETCH))!!;
            el::Node percent=frame.add(frame.root()!!,item(4,true,60,0).height(el::percent(0.1)).align_self(el::Align.STRETCH))!!;
            frame.layout()!!;
            check(frame.bounds(fixed)!!.height == 20 && frame.bounds(capped)!!.height == 30 && frame.bounds(percent)!!.height == 10, "Line stretch expands line boxes before constrained content stretch while preserving fixed and percentage item sizes");
            check(frame.bounds(capped)!!.y == (reversed ? 70 : 0) && frame.bounds(percent)!!.y == (reversed ? 30 : 60), "Item stretch fallback uses final allocated line extent and reversed flex edge");
            frame.prepaint()!!; frame.paint()!!; frame.commit()!!;
        }!!;
    }
    tree.@frame({0,0,100,100},el::box(ROOT,0).column(0,0); el::Frame frame)
    {
        el::Node group=frame.add(frame.root()!!,el::box((el::Key)2,0).height(el::content()).width(el::px(100)).row(0,0).wrap(10).align_content(el::LineAlign.STRETCH))!!;
        (void)frame.add(group,item(3,true,60,20))!!;
        (void)frame.add(group,item(4,true,60,10))!!;
        el::Node next=frame.add(frame.root()!!,el::box((el::Key)5,10))!!;
        frame.layout()!!;
        check(frame.bounds(group)!!.height == 40 && frame.bounds(next)!!.y == 40, "Allocated line space never inflates natural content-height measurement");
        frame.prepaint()!!; frame.paint()!!; frame.commit()!!;
    }!!;
    tree.@frame({0,0,100,100},el::box(ROOT,0).row(0,0); el::Frame frame)
    {
        el::Node group=frame.add(frame.root()!!,el::box((el::Key)2,100).width(el::content()).column(0,0).wrap_reverse(10).align_content(el::LineAlign.STRETCH))!!;
        (void)frame.add(group,item(3,false,60,20))!!;
        (void)frame.add(group,item(4,false,60,10))!!;
        el::Node next=frame.add(frame.root()!!,item(5,true,10,100))!!;
        frame.layout()!!;
        check(frame.bounds(group)!!.width == 40 && frame.bounds(next)!!.x == 40, "Transposed natural content width also excludes allocated free cross space");
        frame.prepaint()!!; frame.paint()!!; frame.commit()!!;
    }!!;
}
fn void fractional_spacing(el::Tree* tree)
{
    el::LineAlign[3] modes={el::LineAlign.SPACE_BETWEEN,el::LineAlign.SPACE_AROUND,el::LineAlign.SPACE_EVENLY};
    float[3] first={0,10.5,15.75};
    float[3] second={41.5,41.5,41.5};
    float[3] third={87,76.5,71.25};
    foreach (i,mode : modes)
    {
        tree.@frame({0,0,100,100},container(true).wrap(3).align_content(mode); el::Frame frame)
        {
            el::Node a=frame.add(frame.root()!!,item(2,true,100,7))!!;
            el::Node b=frame.add(frame.root()!!,item(3,true,100,11))!!;
            el::Node c=frame.add(frame.root()!!,item(4,true,100,13))!!;
            frame.layout()!!;
            check(frame.bounds(a)!!.y == math::ceil(first[i]-0.5f) && frame.bounds(b)!!.y == math::ceil(second[i]-0.5f) && frame.bounds(c)!!.y == math::ceil(third[i]-0.5f), "Fractional distribution adds equal free-space shares to explicit gaps before GPUI device-edge rounding");
            frame.prepaint()!!; frame.paint()!!; frame.commit()!!;
        }!!;
    }
}
fn void? publish(el::Tree* tree, el::LineAlign alignment=el::LineAlign.CENTER, bool commit=true)
{
    tree.@frame({10,20,120,120},el::box(ROOT,0).row(10,0).wrap(10).align(el::Align.START).align_content(alignment).scroll_y(); el::Frame frame)
    {
        (void)frame.add(frame.root()!,item(2,true,60,20).bg(ui::rgb(0xff0000)).on_click((ui::Action)1))!;
        (void)frame.add(frame.root()!,item(3,true,60,10).bg(ui::rgb(0x00ff00)).on_click((ui::Action)2))!;
        // Absolute children must not create a third line or consume free space.
        (void)frame.add(frame.root()!,item(4,true,5,5).absolute().left(el::px(0)).top(el::px(0)))!;
        frame.layout()!; frame.prepaint()!; frame.paint()!; if (commit) frame.commit()!;
    }!;
}
fn void publication(el::Tree* tree)
{
    publish(tree)!!; el::Key[2] path={ROOT,(el::Key)2}; el::ElementId first=tree.find(path[..])!!;
    check(tree.quads()!![0].y == 60 && tree.quads()!![1].y == 90 && tree.hit(25,65)!!.action == (ui::Action)1 && tree.hit(25,95)!!.action == (ui::Action)2, "Nonzero origin/padding and centered line distribution share final paint/hit bounds");
    (void)tree.key(input::Key.TAB,true)!!; check(tree.focused()!!.equals(first), "Line spacing preserves declaration focus order");
    publish(tree,el::LineAlign.FLEX_END,false)!!;
    check(tree.find(path[..])!!.equals(first) && tree.focused()!!.equals(first) && tree.quads()!![0].y == 60 && tree.hit(25,65)!!.action == (ui::Action)1, "Aborted line distribution preserves prior geometry, identity and focus");
    publish(tree,el::LineAlign.FLEX_END)!!;
    check(tree.find(path[..])!!.equals(first) && tree.focused()!!.equals(first) && tree.quads()!![0].y == 90 && tree.hit(25,95)!!.action == (ui::Action)1, "Committed line distribution updates geometry without reordering or replacing keys");
    tree.@frame({0,0,100,100},container(true); el::Frame frame)
    {
        el::LineAlign invalid; *((uint*)&invalid)=99;
        check(@fault_is(frame.add(frame.root()!!,item(5,true,20,10).align_content(invalid)),el::INVALID_ELEMENT), "Forged line alignment rejects during admission");
    }!!;
    tree.@frame({0,0,100,1},container(true).wrap_reverse(math::FLOAT_MAX).align_content(el::LineAlign.SPACE_AROUND); el::Frame frame)
    {
        for (uint i=0;i<3;i++) (void)frame.add(frame.root()!!,item(i+2,true,100,1))!!;
        check(@fault_is(frame.layout(),el::INVALID_ELEMENT), "Distributed-line coordinate overflow rejects before publication");
    }!!;
    check(tree.find(path[..])!!.equals(first) && tree.focused()!!.equals(first) && tree.quads()!![0].y == 90 && tree.hit(25,95)!!.action == (ui::Action)1, "Malformed/overflow line distribution cannot replace committed geometry");
}
fn void overflow_and_scroll(el::Tree* tree)
{
    tree.@frame({0,0,100,60},container(true,true).align_content(el::LineAlign.FLEX_START).scroll_y(); el::Frame frame)
    {
        for (uint i=0;i<4;i++) (void)frame.add(frame.root()!!,item(i+2,true,100,20).bg(ui::rgb(0x112233)).on_click((ui::Action)(i+1)))!!;
        frame.finish()!!;
    }!!;
    el::Key[1] path={ROOT}; el::ElementId root=tree.find(path[..])!!;
    check(tree.scroll_info(root)!!.minimum == -50 && !tree.scroll_info(root)!!.limit, "Overfull line spacing uses only explicit gaps and preserves reversed leading scroll extent");
    el::ScrollResult moved=tree.scroll(5,5,-50)!!;
    check(moved.consumed == -50 && !moved.remaining && @fault_is(tree.hit(5,5),el::STALE_LAYOUT), "Line-aligned overflow uses existing signed motion and stale hit guard");
    // A nonoverflowing spacing change clamps only on commit.
    publish(tree,el::LineAlign.CENTER,false)!!;
    check(tree.scroll_info(root)!!.offset == -50 && tree.scroll_info(root)!!.minimum == -50, "Aborted spacing/range change cannot publish signed clamp");
    publish(tree)!!;
    check(tree.scroll_info(root)!!.offset == 0 && tree.scroll_info(root)!!.minimum == 0 && tree.hit(25,65)!!.action == (ui::Action)1, "Committed spacing/range change clamps offset and publishes matching hit geometry");
}
fn void run()
{
    gpui::App app; app.init()!!; el::Tree tree; tree.init(&app)!!;
    distribution(&tree); edge_cases(&tree); stretch_and_intrinsic(&tree); fractional_spacing(&tree); publication(&tree); overflow_and_scroll(&tree);
    tree.close()!!; app.close()!!;
    io::printn("Line alignment V99 checks passed: all distributions/axes, natural versus allocated stretch, physical/flex edges, empty/single/overflow/nowrap, final input/scroll geometry and rollback");
}
