module margin_checks;
import gpui, ui, ui::elements, input, std::io, std::math, libc;
alias el = module ui::elements;
const ROOT=(el::Key)1;
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("MARGIN CHECK FAILED: %s",message); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch err=#expression) return err == expected;
    return false;
}
fn el::Element axis(bool row, bool reverse=false, float padding=0, float gap=0)
{
    el::Element value=el::box(ROOT,0);
    value=row ? value.row(padding,gap) : value.column(padding,gap);
    return value.reverse(reverse).align(el::Align.START);
}
fn void physical_edges(el::Tree* tree)
{
    el::Margins first={el::margin_px(3),el::margin_px(5),el::margin_px(7),el::margin_px(11)};
    el::Margins second={el::margin_px(4),el::margin_px(2),el::margin_px(6),el::margin_px(3)};
    for (uint mode=0;mode<4;mode++)
    {
        bool row=(mode & 1) == 0; bool reverse=(mode & 2) != 0;
        tree.@frame({0,0,100,80},axis(row,reverse,10,5); el::Frame frame)
        {
            el::Node a=frame.add(frame.root()!!,el::box((el::Key)2,10).width(el::px(20)).margins(first))!!;
            el::Node b=frame.add(frame.root()!!,el::box((el::Key)3,20).width(el::px(30)).margins(second))!!;
            frame.layout()!!;
            check(frame.bounds(a)!!.x == (row ? (reverse ? 63 : 13) : 13) && frame.bounds(a)!!.y == (row ? 15 : (reverse ? 49 : 15)), "Asymmetric physical margins retain their edges in both axes and reverse flow");
            check(frame.bounds(b)!!.x == (row ? (reverse ? 19 : 49) : 14) && frame.bounds(b)!!.y == (row ? 12 : (reverse ? 16 : 43)), "Margins do not collapse and add to explicit sibling gap");
            frame.prepaint()!!; frame.paint()!!; frame.commit()!!;
        }!!;
    }
    tree.@frame({0,0,120,220},axis(false,false,10); el::Frame frame)
    {
        el::Node a=frame.add(frame.root()!!,el::box((el::Key)2,20).width(el::px(20)).margin(el::margin_percent(0.1)))!!;
        el::Node b=frame.add(frame.root()!!,el::box((el::Key)3,20).width(el::px(20)).margin(el::margin_percent(0.1)))!!;
        frame.layout()!!;
        check(frame.bounds(a)!!.x == 20 && frame.bounds(a)!!.y == 20 && frame.bounds(b)!!.y == 60, "All percentage edges resolve against parent content width, including vertical margins");
        frame.prepaint()!!; frame.paint()!!; frame.commit()!!;
    }!!;
    tree.@frame({0,0,100,60},axis(true); el::Frame frame)
    {
        (void)frame.add(frame.root()!!,el::box((el::Key)2,20).width(el::px(30)).margin_left(el::margin_px(-10)).margin_right(el::margin_px(-5)).bg(ui::rgb(0xff0000)).on_click((ui::Action)1))!!;
        (void)frame.add(frame.root()!!,el::box((el::Key)3,20).width(el::px(20)).bg(ui::rgb(0x00ff00)).on_click((ui::Action)2))!!;
        frame.finish()!!;
    }!!;
    check(tree.quads()!![0].width == 20 && tree.quads()!![1].x == 15 && tree.hit(17,5)!!.action == (ui::Action)2, "Negative margins allow overlap while clipping and declaration paint/hit order retain actual border boxes");
}
fn void sizing(el::Tree* tree)
{
    tree.@frame({0,0,200,100},axis(false); el::Frame frame)
    {
        el::Node group=frame.add(frame.root()!!,el::box((el::Key)2,0).height(el::content()).row(2,5).align_self(el::Align.START))!!;
        (void)frame.add(group,el::box((el::Key)3,10).width(el::px(20)).margin_x(el::margin_px(10)).margin_top(el::margin_px(3)).margin_bottom(el::margin_px(7)))!!;
        (void)frame.add(group,el::box((el::Key)4,10).width(el::px(10)).margin_left(el::margin_px(5)))!!;
        el::Node next=frame.add(frame.root()!!,el::box((el::Key)5,10))!!;
        frame.layout()!!;
        check(frame.bounds(group)!!.width == 64 && frame.bounds(group)!!.height == 24 && frame.bounds(next)!!.y == 24, "Intrinsic main sums and cross maximum include outer margins before parent padding");
        frame.prepaint()!!; frame.paint()!!; frame.commit()!!;
    }!!;
    for (uint mode=0;mode<3;mode++)
    {
        tree.@frame({0,0,100,100},axis(true,false,0,10); el::Frame frame)
        {
            el::Element a=el::box((el::Key)2,20).width(el::px(mode ? 80 : 20)).margin_x(el::margin_px(5));
            el::Element b=el::box((el::Key)3,20).width(el::px(mode ? 80 : 20)).margin_x(el::margin_px(5));
            if (!mode) { a=a.grow(); b=b.grow(); }
            else { a=a.shrink(); b=b.shrink(); }
            if (mode == 2) a=a.width(el::px(80).between(50,100));
            el::Node first=frame.add(frame.root()!!,a)!!; el::Node second=frame.add(frame.root()!!,b)!!;
            frame.layout()!!;
            check(frame.bounds(first)!!.x == 5 && frame.bounds(first)!!.width == (mode == 2 ? 50 : 35) && frame.bounds(second)!!.x == (mode == 2 ? 75 : 60) && frame.bounds(second)!!.width == (mode == 2 ? 20 : 35), "Flex free space/deficit includes fixed margins while shrink bases and min freezing remain border-sized");
            frame.prepaint()!!; frame.paint()!!; frame.commit()!!;
        }!!;
    }
    tree.@frame({0,0,100,100},axis(false,false,0,10).scroll_y(); el::Frame frame)
    {
        el::Node a=frame.add(frame.root()!!,el::box((el::Key)2,20).margin_y(el::margin_px(30)).shrink())!!;
        el::Node b=frame.add(frame.root()!!,el::box((el::Key)3,20).margin_y(el::margin_px(30)).shrink())!!;
        frame.layout()!!;
        check(!frame.bounds(a)!!.height && !frame.bounds(b)!!.height && frame.bounds(b)!!.y == 100, "Fixed margins never shrink after border sizes reach zero");
        frame.prepaint()!!; frame.paint()!!; frame.commit()!!;
    }!!;
    el::Key[1] root={ROOT}; check(tree.scroll_info(tree.find(root[..])!!)!!.limit == 30, "Trailing margin remains in scroll extent after all shrinkable size is exhausted");
}
fn void main_auto(el::Tree* tree)
{
    float[3] forward={80,30,55}; float[3] reverse={50,0,25};
    for (uint direction=0;direction<4;direction++)
    {
        bool row=(direction & 1) == 0; bool reversed=(direction & 2) != 0;
        for (uint mode=0;mode<3;mode++)
        {
            tree.@frame({0,0,100,100},axis(row,reversed,0,10).justify(el::Justify.END); el::Frame frame)
            {
                el::Node a=frame.add(frame.root()!!,el::box((el::Key)2,20).width(el::px(20)))!!;
                el::Element value=el::box((el::Key)3,20).width(el::px(20));
                if (row)
                {
                    if (mode != 1) value=value.margin_left(el::margin_auto());
                    if (mode != 0) value=value.margin_right(el::margin_auto());
                }
                else
                {
                    if (mode != 1) value=value.margin_top(el::margin_auto());
                    if (mode != 0) value=value.margin_bottom(el::margin_auto());
                }
                el::Node b=frame.add(frame.root()!!,value)!!; frame.layout()!!;
                check((row ? frame.bounds(a)!!.x : frame.bounds(a)!!.y) == (reversed ? 80 : 0) && (row ? frame.bounds(b)!!.x : frame.bounds(b)!!.y) == (reversed ? reverse[mode] : forward[mode]), "Post-flex main auto shares are physical, independent of reverse and consume free space before justification");
                frame.prepaint()!!; frame.paint()!!; frame.commit()!!;
            }!!;
        }
    }
    for (uint mode=0;mode<2;mode++)
    {
        tree.@frame({0,0,100,100},axis(true,false,0,10); el::Frame frame)
        {
            el::Element value=el::box((el::Key)2,20).width(el::px(20)).grow();
            if (mode) value=value.width(el::px(20).between(0,40));
            el::Node a=frame.add(frame.root()!!,value)!!;
            el::Node b=frame.add(frame.root()!!,el::box((el::Key)3,20).width(el::px(20)).margin_left(el::margin_auto()))!!;
            frame.layout()!!;
            check(frame.bounds(a)!!.width == (mode ? 40 : 70) && frame.bounds(b)!!.x == 80, "Growth runs before auto margins; bounded growth leaves only its residual for auto allocation");
            frame.prepaint()!!; frame.paint()!!; frame.commit()!!;
        }!!;
    }
    tree.@frame({0,0,100,100},axis(true); el::Frame frame)
    {
        el::Node a=frame.add(frame.root()!!,el::box((el::Key)2,20).width(el::px(60)).margin_x(el::margin_auto()))!!;
        el::Node b=frame.add(frame.root()!!,el::box((el::Key)3,20).width(el::px(60)).margin_x(el::margin_auto()))!!;
        frame.layout()!!;
        check(frame.bounds(a)!!.x == 0 && frame.bounds(b)!!.x == 60, "Overflowing main auto margins remain zero instead of creating negative shares");
        frame.prepaint()!!; frame.paint()!!; frame.commit()!!;
    }!!;
}
fn void nested_and_relative(el::Tree* tree)
{
    for (uint direction=0;direction<2;direction++)
    {
        bool row=direction == 0;
        tree.@frame({0,0,100,100},axis(!row); el::Frame frame)
        {
            el::Element style=el::box((el::Key)2,row ? 0 : 100);
            style=row ? style.width(el::px(100)).height(el::content()).row(0,0) : style.width(el::content()).column(0,0);
            el::Node group=frame.add(frame.root()!!,style.wrap(5).align_self(el::Align.START))!!;
            for (uint i=0;i<3;i++)
            {
                el::Element child=el::box((el::Key)(i+3),row ? 10 : 40).width(el::px(row ? 40 : 10));
                child=row ? child.margin_x(el::margin_px(10)).margin_y(el::margin_px(5)) : child.margin_x(el::margin_px(5)).margin_y(el::margin_px(10));
                (void)frame.add(group,child)!!;
            }
            el::Node next=frame.add(frame.root()!!,el::box((el::Key)8,10).width(el::px(10)))!!;
            frame.layout()!!;
            check((row ? frame.bounds(group)!!.height : frame.bounds(group)!!.width) == 70 && (row ? frame.bounds(next)!!.y : frame.bounds(next)!!.x) == 70, "Responsive outer line extents propagate through content ancestors in both axes");
            frame.prepaint()!!; frame.paint()!!; frame.commit()!!;
        }!!;
    }
    tree.@frame({0,0,100,100},axis(false); el::Frame frame)
    {
        el::Node group=frame.add(frame.root()!!,el::box((el::Key)2,0).height(el::content()).row(0,0).align_self(el::Align.START))!!;
        (void)frame.add(group,el::box((el::Key)3,10).width(el::px(20)).margin(el::margin_auto()))!!;
        frame.layout()!!;
        check(frame.bounds(group)!!.width == 20 && frame.bounds(group)!!.height == 10, "Intrinsic measurement treats unresolved auto margins as zero");
        frame.prepaint()!!; frame.paint()!!; frame.commit()!!;
    }!!;
    tree.@frame({0,0,100,100},axis(true,true,0,5); el::Frame frame)
    {
        el::Node a=frame.add(frame.root()!!,el::box((el::Key)2,20).width(el::px(20)).margin(el::margin_px(5)).left(el::px(-7)))!!;
        el::Node b=frame.add(frame.root()!!,el::box((el::Key)3,20).width(el::px(20)).margin(el::margin_px(5)))!!;
        frame.layout()!!;
        check(frame.bounds(a)!!.x == 68 && frame.bounds(b)!!.x == 40 && frame.bounds(a)!!.y == 5, "Relative offsets shift the final margin box without changing reserved reverse flow space");
        frame.prepaint()!!; frame.paint()!!; frame.commit()!!;
    }!!;
}
fn void cross_auto_and_stretch(el::Tree* tree)
{
    for (uint mode=0;mode<4;mode++)
    {
        tree.@frame({0,0,100,100},axis(true).align(mode == 3 ? el::Align.STRETCH : el::Align.END); el::Frame frame)
        {
            el::Element value=el::box((el::Key)2,20).width(el::px(20));
            if (mode != 1) value=value.margin_top(el::margin_auto());
            if (mode != 0) value=value.margin_bottom(el::margin_auto());
            if (mode == 3) value=value.height(el::content()).label("A",1,ui::rgb(0xffffff));
            el::Node a=frame.add(frame.root()!!,value)!!; frame.layout()!!;
            check(frame.bounds(a)!!.y == (mode == 0 ? 80 : mode == 1 ? 0 : mode == 2 ? 40 : 46.5) && frame.bounds(a)!!.height == (mode == 3 ? 7 : 20), "Cross auto overrides alignment and prevents content stretch while sharing free space");
            frame.prepaint()!!; frame.paint()!!; frame.commit()!!;
        }!!;
    }
    tree.@frame({0,0,100,100},axis(true).align(el::Align.END); el::Frame frame)
    {
        el::Node a=frame.add(frame.root()!!,el::box((el::Key)2,120).width(el::px(20)).margin_top(el::margin_auto()).margin_bottom(el::margin_px(5)))!!;
        el::Node b=frame.add(frame.root()!!,el::box((el::Key)3,120).width(el::px(20)).margin_top(el::margin_px(5)).margin_bottom(el::margin_auto()))!!;
        frame.layout()!!;
        check(frame.bounds(a)!!.y == 0 && frame.bounds(b)!!.y == 5, "Overflowing cross auto retains readable physical start rather than following alignment");
        frame.prepaint()!!; frame.paint()!!; frame.commit()!!;
    }!!;
    for (uint reversed=0;reversed<2;reversed++)
    {
        el::Element root=axis(true).align_content(el::LineAlign.STRETCH);
        root=reversed ? root.wrap_reverse() : root.wrap();
        tree.@frame({0,0,100,100},root; el::Frame frame)
        {
            el::Node a=frame.add(frame.root()!!,el::box((el::Key)2,0).height(el::content().between(0,60)).width(el::px(20)).margin_top(el::margin_px(5)).margin_bottom(el::margin_px(15)).align_self(el::Align.STRETCH))!!;
            frame.layout()!!;
            check(frame.bounds(a)!!.height == 60 && frame.bounds(a)!!.y == (reversed ? 25 : 5), "Line/item stretch subtracts outer margins before max clamp and flex-edge fallback");
            frame.prepaint()!!; frame.paint()!!; frame.commit()!!;
        }!!;
    }
}
fn void wrap_and_absolute(el::Tree* tree)
{
    for (uint reversed=0;reversed<2;reversed++)
    {
        el::Element root=axis(true).scroll_y(); root=reversed ? root.wrap_reverse(5) : root.wrap(5);
        tree.@frame({0,0,100,40},root; el::Frame frame)
        {
            el::Node first;
            el::Node last;
            for (uint i=0;i<3;i++)
            {
                el::Node node=frame.add(frame.root()!!,el::box((el::Key)(i+2),10).width(el::px(40)).margin_x(el::margin_px(10)).margin_y(el::margin_px(5)).bg(ui::rgb(0x123456)))!!;
                if (!i) first=node;
                last=node;
            }
            frame.layout()!!;
            check(frame.bounds(first)!!.x == 10 && frame.bounds(first)!!.y == (reversed ? 25 : 5) && frame.bounds(last)!!.y == (reversed ? -25 : 55), "Outer main sizes form lines and outer cross sizes set reverse/forward line extents");
            frame.prepaint()!!; frame.paint()!!; frame.commit()!!;
        }!!;
        el::Key[1] path={ROOT}; el::ScrollInfo info=tree.scroll_info(tree.find(path[..])!!)!!;
        check(info.minimum == (reversed ? -30 : 0) && info.limit == (reversed ? 0 : 30), "Leading/trailing outer margins participate in signed scroll envelope");
    }
    tree.@frame({0,0,200,120},axis(true,true,10).margin(el::margin_px(99)); el::Frame frame)
    {
        el::Node a=frame.add(frame.root()!!,el::box((el::Key)2,0).height(el::content()).absolute().left(el::px(10)).right(el::px(20)).top(el::px(5)).bottom(el::px(15))
            .margins({el::margin_px(3),el::margin_px(5),el::margin_px(7),el::margin_px(11)}))!!;
        frame.layout()!!;
        check(frame.bounds(frame.root()!!)!!.width == 200 && frame.bounds(a)!!.x == 23 && frame.bounds(a)!!.y == 20 && frame.bounds(a)!!.width == 140 && frame.bounds(a)!!.height == 64, "Root viewport ignores own margins; absolute opposing anchors stretch border size inside physical margins");
        frame.prepaint()!!; frame.paint()!!; frame.commit()!!;
    }!!;
    tree.@frame({0,0,200,120},axis(false,true); el::Frame frame)
    {
        el::Node a=frame.add(frame.root()!!,el::box((el::Key)2,10).width(el::px(20)).absolute().left(el::px(0)).right(el::px(0)).top(el::px(0)).bottom(el::px(0)).margin(el::margin_auto()))!!;
        el::Node b=frame.add(frame.root()!!,el::box((el::Key)3,10).width(el::px(20)).absolute().left(el::px(10)).right(el::px(10)).margin_left(el::margin_auto()).margin_right(el::margin_px(5)))!!;
        frame.layout()!!;
        check(frame.bounds(a)!!.x == 90 && frame.bounds(a)!!.y == 55 && frame.bounds(b)!!.x == 165, "Absolute auto margins distribute opposing-anchor free space independently of parent flow direction");
        frame.prepaint()!!; frame.paint()!!; frame.commit()!!;
    }!!;
}
fn void? published(el::Tree* tree, float margin=10, bool commit=true)
{
    tree.@frame({0,0,100,60},axis(false).scroll_y(); el::Frame frame)
    {
        (void)frame.add(frame.root()!,el::box((el::Key)2,20).width(el::px(20)).margin(el::margin_px(margin)).bg(ui::rgb(0xff0000)).on_click((ui::Action)1))!;
        (void)frame.add(frame.root()!,el::box((el::Key)3,20).width(el::px(20)).margin(el::margin_px(margin)).bg(ui::rgb(0x00ff00)).on_click((ui::Action)2))!;
        frame.layout()!; frame.prepaint()!; frame.paint()!; if (commit) frame.commit()!;
    }!;
}
fn void publication(el::Tree* tree)
{
    published(tree)!!; el::Key[2] path={ROOT,(el::Key)2}; el::ElementId first=tree.find(path[..])!!;
    check(!tree.hit(5,15)!!.action && !tree.hit(15,5)!!.action && tree.hit(15,15)!!.id.equals(first) && tree.quads()!![0].x == 10 && tree.quads()!![0].width == 20, "Margins create blank space without enlarging painted or interactive border box");
    tree.focus(first)!!; published(tree,0,false)!!;
    check(tree.find(path[..])!!.equals(first) && tree.focused()!!.equals(first) && tree.quads()!![0].x == 10 && !tree.hit(5,15)!!.action, "Aborted margin change preserves keyed identity, focus and paint/hits");
    published(tree,0)!!;
    check(tree.find(path[..])!!.equals(first) && tree.focused()!!.equals(first) && tree.hit(5,15)!!.id.equals(first), "Committed margin change preserves identity/focus while updating visible geometry");
    published(tree)!!;
    el::Key[1] root_path={ROOT}; el::ElementId root=tree.find(root_path[..])!!;
    check(tree.scroll_info(root)!!.limit == 20, "Positive trailing margin extends direct-child scroll range");
    el::ScrollResult moved=tree.scroll(15,15,15)!!;
    check(moved.consumed == 15 && !moved.remaining && @fault_is(tree.hit(15,15),el::STALE_LAYOUT), "Margin-aware scroll invalidates old geometry");
    published(tree)!!;
    check(tree.scroll_info(root)!!.offset == 15 && tree.hit(15,1)!!.id.equals(first) && tree.hit(15,1)!!.bounds.height == 15, "Keyed offset retains exact clipped border hit after margin-aware rebuild");
    published(tree,0,false)!!;
    check(tree.scroll_info(root)!!.offset == 15 && tree.scroll_info(root)!!.limit == 20, "Aborted margin shrink preserves committed range/offset");
    published(tree,0)!!;
    check(!tree.scroll_info(root)!!.offset && !tree.scroll_info(root)!!.limit, "Committed margin shrink clamps retained offset");
    tree.@frame({0,0,100,60},axis(false); el::Frame frame)
    {
        el::Margin invalid; *((uint*)&invalid.kind)=99;
        check(@fault_is(frame.add(frame.root()!!,el::box((el::Key)4,10).margin(invalid)),el::INVALID_ELEMENT), "Malformed margin kind rejects with ordinary runtime guard");
        float infinity=math::FLOAT_MAX; infinity*=2;
        check(@fault_is(frame.add(frame.root()!!,el::box((el::Key)4,10).margin(el::margin_px(infinity))),el::INVALID_ELEMENT), "Nonfinite margin rejects during admission");
    }!!;
    tree.@frame({0,0,100,60},axis(false); el::Frame frame)
    {
        (void)frame.add(frame.root()!!,el::box((el::Key)4,10).margin(el::margin_percent(math::FLOAT_MAX)))!!;
        check(@fault_is(frame.layout(),el::INVALID_ELEMENT), "Percentage margin multiplication overflow rejects before publication");
    }!!;
    tree.@frame({0,0,100,60},axis(false).align(el::Align.STRETCH); el::Frame frame)
    {
        (void)frame.add(frame.root()!!,el::box((el::Key)4,10).width(el::content().between(0,10)).margin_x(el::margin_px(-math::FLOAT_MAX)))!!;
        check(@fault_is(frame.layout(),el::INVALID_ELEMENT), "Negative-margin stretch overflow rejects before max constraint can conceal invalid arithmetic");
    }!!;
    check(tree.find(path[..])!!.equals(first) && tree.focused()!!.equals(first) && tree.hit(5,15)!!.id.equals(first), "Failed margin math/admission leaves committed identity/focus/input geometry intact");
}
fn void run()
{
    gpui::App app; app.init()!!; el::Tree tree; tree.init(&app)!!;
    physical_edges(&tree); sizing(&tree); main_auto(&tree); nested_and_relative(&tree); cross_auto_and_stretch(&tree); wrap_and_absolute(&tree); publication(&tree);
    tree.close()!!; app.close()!!;
    io::printn("Margin V100 checks passed: signed/percentage/auto edges, intrinsic/flex/wrap/line sizing, reverse/stretch/absolute placement, border-only paint/hits, outer scroll and rollback");
}
