module scroll_query_checks;
import gpui, ui, std::io, std::math, libc;
import ui::elements @public;
alias el = module ui::elements;
const ROOT=(el::Key)1;
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("SCROLL QUERY CHECK FAILED: %s",message); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch err=#expression) return err == expected;
    return false;
}
fn void? list(el::Tree* tree, el::ScrollHandle handle, bool row=false, bool reverse=false, float first=20, uint count=8, bool commit=true)
{
    el::Element root=el::box(ROOT,0);
    root=row ? root.row(0,0) : root.column(0,0);
    tree.@frame({10,20,60,60},root.reverse(reverse).align(el::Align.START).scroll_xy().track_scroll(handle); el::Frame frame)
    {
        for (uint i=0;i<count;i++)
        {
            float main=i ? 20 : first;
            (void)frame.add(frame.root()!,el::box((el::Key)(i+2),row ? 80 : main).width(el::px(row ? main : 80)).bg(ui::rgb(0x123456)))!;
        }
        frame.layout()!; frame.prepaint()!; frame.paint()!; if (commit) frame.commit()!;
    }!;
}
fn void axes(gpui::App* app)
{
    el::ScrollRegistry registry; registry.init(app)!!;
    for (uint mode=0;mode<4;mode++)
    {
        bool row=(mode & 1) != 0; bool reverse=(mode & 2) != 0;
        el::ScrollHandle handle=registry.create()!!; el::Tree tree; tree.init(app)!!;
        float offset=reverse ? -25 : 25;
        handle.set_offset(row ? (el::ScrollDelta){offset,10} : (el::ScrollDelta){10,offset})!!;
        list(&tree,handle,row,reverse)!!;
        uint start=row ? handle.left_item()!! : handle.top_item()!!;
        uint end=row ? handle.right_item()!! : handle.bottom_item()!!;
        el::ScrollAnchor first=row ? handle.logical_scroll_left()!! : handle.logical_scroll_top()!!;
        el::ScrollAnchor last=row ? handle.logical_scroll_right()!! : handle.logical_scroll_bottom()!!;
        check(start == (reverse ? 4 : 1) && end == (reverse ? 1 : 4) && first.index == start && last.index == end,
            "Physical edge indices support both axes and reverse declaration order");
        check(first.offset == (reverse ? -15 : -5) && last.offset == (reverse ? 5 : 15), "Logical anchors report signed child edge minus nonzero viewport origin");
        uint[4] visible; check(handle.visible_items(visible[..])!! == 4 && visible[0] == 1 && visible[1] == 2 && visible[2] == 3 && visible[3] == 4,
            "Strict local visibility returns declaration-order indices independent of reverse physical order");
        uint[3] short_output={99,98,97};
        check(@fault_is(handle.visible_items(short_output[..]),el::CAPACITY) && short_output[0] == 99 && short_output[2] == 97,
            "Short caller output rejects before any visible index is written");
        el::ScrollDelta max=handle.max_offset()!!;
        check((row ? max.x : max.y) == (reverse ? 0 : 100), "Maximum offset exposes the retained physical range convention");
        el::ScrollAxis axis=row ? el::ScrollAxis.HORIZONTAL : el::ScrollAxis.VERTICAL;
        handle.restore_anchor(first,axis)!!;
        list(&tree,handle,row,reverse,40,8,false)!!;
        check((row ? handle.offset()!!.x : handle.offset()!!.y) == offset && handle.info()!!.pending,
            "Aborted restore retains committed offset and queued anchor");
        list(&tree,handle,row,reverse,40)!!;
        el::ScrollAnchor restored=handle.logical_position(axis)!!;
        check(restored.index == first.index && restored.offset == first.offset && (row ? handle.offset()!!.x : handle.offset()!!.y) == (reverse ? -45 : 45) &&
            (row ? handle.offset()!!.y : handle.offset()!!.x) == 10,
            "Anchor restore preserves item-relative edge position after preceding size changes and leaves orthogonal axis alone");
        handle.restore_anchor(last,axis,el::ScrollEdge.END)!!; list(&tree,handle,row,reverse)!!;
        restored=handle.logical_position(axis,el::ScrollEdge.END)!!;
        check(restored.index == last.index && restored.offset == last.offset && (row ? handle.offset()!!.x : handle.offset()!!.y) == offset,
            "Trailing-edge anchor restore independently preserves the saved bottom/right relationship");
        tree.close()!!; handle.release()!!;
    }
    registry.close()!!;
}
fn void boundaries_and_empty(gpui::App* app)
{
    el::ScrollRegistry registry; registry.init(app)!!; el::ScrollHandle handle=registry.create()!!;
    uint[8] visible;
    check(!handle.top_item()!! && !handle.bottom_item()!! && !handle.logical_scroll_top()!!.offset && !handle.visible_items(visible[:0])!!,
        "Unbound empty handle uses zero edge index/offset and no visible writes");
    el::Tree tree; tree.init(app)!!;
    list(&tree,handle,false,false,20,0)!!;
    check(!handle.left_item()!! && !handle.logical_scroll_right()!!.offset && !handle.visible_items(visible[:0])!!,
        "Committed empty content retains deterministic query results");
    handle.set_offset({0,20})!!; list(&tree,handle)!!;
    check(handle.top_item()!! == 1 && handle.bottom_item()!! == 3 && handle.visible_items(visible[..])!! == 3 && visible[0] == 1 && visible[2] == 3,
        "Leading/trailing edge inclusion excludes children merely touching the opposite viewport boundary");
    handle.restore_anchor({10,-5})!!; list(&tree,handle)!!;
    check(handle.info()!!.pending, "Future anchor index remains pending until content exists");
    list(&tree,handle,false,false,20,20)!!;
    check(!handle.info()!!.pending && handle.offset()!!.y == 205 && handle.logical_scroll_top()!!.index == 10 && handle.logical_scroll_top()!!.offset == -5,
        "Future index restore applies its preserved edge offset when content arrives");
    handle.restore_anchor({19,-5})!!; list(&tree,handle,false,false,20,20)!!;
    check(handle.offset()!!.y == 340 && !handle.info()!!.pending, "Requested anchor clamps at physical range when exact restoration is impossible");
    tree.close()!!; handle.release()!!; registry.close()!!;
}
fn void? scattered_frame(el::Tree* tree, el::ScrollHandle handle, float middle=30)
{
    tree.@frame({10,20,60,60},el::box(ROOT,0).column(0,0).scroll_xy().track_scroll(handle); el::Frame frame)
    {
        (void)frame.add(frame.root()!,el::box((el::Key)2,20).width(el::px(20)).absolute().top(el::px(80)))!;
        (void)frame.add(frame.root()!,el::box((el::Key)3,20).width(el::px(20)).absolute())!;
        (void)frame.add(frame.root()!,el::box((el::Key)4,10).width(el::px(20)).absolute().top(el::px(middle)))!;
        (void)frame.add(frame.root()!,el::box((el::Key)5,10).width(el::px(10)).absolute())!;
        (void)frame.add(frame.root()!,el::box((el::Key)6,10).width(el::px(10)).absolute().left(el::px(100)))!;
        frame.finish()!;
    }!;
}
fn void arbitrary_order_and_guards(gpui::App* app)
{
    el::ScrollRegistry registry; registry.init(app)!!; el::ScrollHandle handle=registry.create()!!;
    el::Tree tree; tree.init(app)!!; scattered_frame(&tree,handle)!!;
    uint[5] output={99,99,99,99,99};
    check(handle.top_item()!! == 1 && handle.bottom_item()!! == 0 && handle.logical_scroll_bottom()!!.offset == 40,
        "Unsorted absolute children use interval coverage then physical following-child fallback in a gap");
    check(handle.visible_items(output[..])!! == 3 && output[0] == 1 && output[1] == 2 && output[2] == 3 && output[3] == 99,
        "Local visibility includes overlapping children, rejects the offscreen cross axis and preserves unused output tail");
    handle.set_offset({0,20})!!; scattered_frame(&tree,handle)!!;
    check(handle.top_item()!! == 2 && handle.logical_scroll_top()!!.offset == 10 && handle.visible_items(output[..])!! == 1 && output[0] == 2,
        "Gap anchor and strict two-axis visibility remain distinct queries");
    el::ScrollAnchor anchor=handle.logical_scroll_top()!!; handle.restore_anchor(anchor)!!;
    scattered_frame(&tree,handle,50)!!;
    check(handle.offset()!!.y == 40 && handle.logical_scroll_top()!!.offset == 10, "Gap-relative anchor restoration follows fresh absolute child geometry");
    (void)tree.scroll_by(15,25,{1,-1})!!;
    output[0]=77;
    check(@fault_is(handle.top_item(),el::STALE_LAYOUT) && @fault_is(handle.logical_scroll_top(),el::STALE_LAYOUT) &&
        @fault_is(handle.visible_items(output[..]),el::STALE_LAYOUT) && output[0] == 77, "Every world-geometry query rejects stale layout without mutating caller output");
    scattered_frame(&tree,handle,50)!!;
    el::ScrollAxis axis; *((uint*)&axis)=99;
    el::ScrollEdge edge; *((uint*)&edge)=99;
    check(@fault_is(handle.edge_item(axis,el::ScrollEdge.START),el::INVALID_ELEMENT) && @fault_is(handle.logical_position(el::ScrollAxis.VERTICAL,edge),el::INVALID_ELEMENT),
        "Forged query axis/edge rejects with runtime guards");
    ulong revision=el::scroll_data(handle)!!.revision;
    float infinity=math::FLOAT_MAX; infinity*=2;
    check(@fault_is(handle.restore_anchor({0,infinity}),el::INVALID_ELEMENT) && @fault_is(handle.restore_anchor({0,0},axis),el::INVALID_ELEMENT) &&
        el::scroll_data(handle)!!.revision == revision && !handle.info()!!.pending, "Invalid anchor/axis leaves request revision and pending state unchanged");
    uint thread=app.thread; app.thread++;
    check(@fault_is(handle.visible_items(output[..]),gpui::WRONG_THREAD), "Queries validate app thread before private snapshot access"); app.thread=thread;
    tree.close()!!; handle.release()!!; registry.close()!!;
}
fn void run()
{
    gpui::App app; app.init()!!;
    axes(&app); boundaries_and_empty(&app); arbitrary_order_and_guards(&app); app.close()!!;
    io::printn("Scroll query V103 checks passed: both/reversed axes, edge/gap/overlap/empty geometry, atomic visible indices, logical anchor restore across layout changes and stale/runtime guards");
}
