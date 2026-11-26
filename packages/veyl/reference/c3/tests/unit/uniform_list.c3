module uniform_list_checks;
import gpui, ui, std::io, std::math, libc;
import ui::elements @public;
alias el=module ui::elements;
excuse { ROW_FAILED }
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("UNIFORM LIST CHECK FAILED: %s",message); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch err=#expression) return err == expected;
    return false;
}
fn uint? draw(el::Tree* tree, el::ScrollHandle handle, el::UniformListSpec spec={1000000,20,1,false},
    float height=60, bool commit=true, bool fail=false, float inset=0)
{
    uint built=0;
    tree.@frame({10,20,80,height},el::box((el::Key)1,0).column(0,0); el::Frame frame)
    {
        el::Node list=frame.uniform_list(frame.root()!,el::box((el::Key)2,height),spec,handle)!;
        check(@fault_is(frame.add(list,el::box((el::Key)3,1)),el::WRONG_PHASE),"List rows must be materialized through viewport scope");
        frame.layout()!;
        check(@fault_is(frame.prepaint(),el::WRONG_PHASE),"Unmaterialized list cannot publish");
        frame.@uniform_rows(list; uint index, el::Node row)
        {
            built++;
            check(@fault_is(frame.add(frame.root()!,el::box((el::Key)99,1)),el::WRONG_PHASE) &&
                @fault_is(frame.layout(),el::WRONG_PHASE),"Row callback cannot mutate outside row or enter layout");
            (void)frame.add(row,el::box((el::Key)7,spec.item_height-inset).relative().top(el::px(inset)).bg(ui::rgb(0x225588)).on_click((ui::Action)(index+1)))!;
            if (fail) return ROW_FAILED~;
        }!;
        frame.prepaint()!; frame.paint()!;
        if (commit) frame.commit()!;
    }!;
    return built;
}
fn void ranges_and_identity(gpui::App* app)
{
    el::ScrollRegistry registry; registry.init(app)!!; el::ScrollHandle handle=registry.create()!!;
    el::Tree tree; tree.init(app)!!;
    check(draw(&tree,handle)!! == 4 && handle.children_count()!! == 1000000 && handle.max_offset()!!.y == 19999940,
        "Million logical rows build only viewport plus overscan and expose full scroll range/count");
    uint[8] visible; check(handle.visible_items(visible[..])!! == 3 && visible[0] == 0 && visible[2] == 2,
        "Strict visible queries exclude overscan and exact trailing boundary");
    el::Key[4] path={(el::Key)1,(el::Key)2,(el::Key)2,(el::Key)7};
    el::ElementId retained=tree.find(path[..])!!;
    handle.set_offset({0,10})!!; check(draw(&tree,handle)!! == 5 && tree.find(path[..])!!.equals(retained),
        "Overlapping visible keyed rows keep identity across fractional scrolling");
    handle.scroll_to_top_of_item(500000)!!; check(draw(&tree,handle)!! == 5 && handle.offset()!!.y == 10000000 && handle.top_item()!! == 500000,
        "Programmatic jump materializes distant model indices without preceding rows");
    check(@fault_is(tree.find(path[..]),el::STALE_ELEMENT),"Omitted rows retire retained identity");
    check(handle.child_bounds(500001)!!.y == 40 && handle.child_bounds(0)!!.y == -9999980,
        "Logical child geometry uses full model and double subtraction");
    check(tree.hit(20,30)!!.action == (ui::Action)500001 && tree.hit(20,70)!!.action == (ui::Action)500003,
        "Distant materialized children paint and hit at small viewport coordinates");
    el::UniformListInfo info=handle.uniform_info()!!;
    check(info.first == 499999 && info.end == 500004,"Copied list metadata reports bounded physical materialization");
    uint[2] short_output={99,98};
    check(@fault_is(handle.visible_items(short_output[..]),el::CAPACITY) && short_output[0] == 99 && short_output[1] == 98,
        "Virtual visible output checks capacity before writes");
    handle.scroll_to_bottom()!!; check(draw(&tree,handle)!! == 4 && handle.bottom_item()!! == 999999 && handle.offset()!!.y == 19999940,
        "Bottom scroll fills final viewport without constructing the model");
    el::ScrollAnchor saved=handle.logical_scroll_bottom()!!;
    handle.restore_anchor(saved,el::ScrollAxis.VERTICAL,el::ScrollEdge.END)!!;
    check(draw(&tree,handle,{1000000,20,1,false},100)!! == 6 && handle.logical_scroll_bottom()!!.index == saved.index && handle.logical_scroll_bottom()!!.offset == saved.offset,
        "Viewport resize preserves requested trailing logical anchor");
    handle.scroll_to_top()!!; (void)draw(&tree,handle)!!;
    el::ScrollResult2D moved=tree.scroll_by(20,30,{0,25})!!;
    check(moved.consumed.y == 25 && @fault_is(handle.top_item(),el::STALE_LAYOUT),"Wheel-like scroll invalidates virtual geometry until rebuild");
    (void)draw(&tree,handle)!!; check(handle.top_item()!! == 1 && handle.logical_scroll_top()!!.offset == -5,
        "Rebuild selects rows from current keyed wheel offset");
    tree.close()!!; handle.release()!!; registry.close()!!;
}
fn void rollback_and_flipped(gpui::App* app)
{
    el::ScrollRegistry registry; registry.init(app)!!; el::ScrollHandle handle=registry.create()!!;
    el::Tree tree; tree.init(app,el::LEGACY_TREE_LIMITS)!!; handle.set_offset({0,0})!!; (void)draw(&tree,handle,{100,20,0,true})!!;
    uint[4] visible;
    check(handle.top_item()!! == 99 && handle.bottom_item()!! == 97 && handle.visible_items(visible[..])!! == 3 && visible[0] == 99 && visible[2] == 97,
        "Flipped lists map physical viewport to descending logical indices");
    handle.scroll_to_top_of_item(20)!!;
    check(@fault_is(draw(&tree,handle,{100,20,0,true},60,true,true),ROW_FAILED) && handle.info()!!.pending && handle.offset()!!.y == 0 && handle.top_item()!! == 99,
        "Callback failure retains published rows, offset and pending request");
    (void)draw(&tree,handle,{100,20,0,true},60,false)!!;
    check(handle.info()!!.pending && handle.offset()!!.y == 0,"Aborted finished frame also preserves request and metadata");
    (void)draw(&tree,handle,{100,20,0,true})!!;
    check(handle.offset()!!.y == 1580 && handle.top_item()!! == 20 && !handle.info()!!.pending,
        "Successful retry consumes request with flipped logical mapping");
    handle.scroll_to_top()!!; (void)draw(&tree,handle,{100,20,0,false},60,true,false,5)!!;
    el::Key[4] nested_path={(el::Key)1,(el::Key)2,(el::Key)2,(el::Key)7};
    handle.reveal(tree.find(nested_path[..])!!,{.y=el::RevealAlign.START})!!;
    (void)draw(&tree,handle,{100,20,0,false},60,true,false,5)!!;
    check(handle.offset()!!.y == 25 && !handle.info()!!.pending && handle.visible_items(visible[..])!! == 4,
        "Exact descendant alignment retains newly exposed edge row even with configured overscan zero");
    handle.scroll_to_top_of_item(200)!!; (void)draw(&tree,handle,{100,20,0,true})!!;
    check(handle.info()!!.pending,"Future logical index stays pending");
    (void)draw(&tree,handle,{300,20,0,true})!!;
    check(!handle.info()!!.pending && handle.top_item()!! == 200,"Future index resolves after count grows");
    check(@fault_is(draw(&tree,handle,{1000000,1,0,false},100),el::CAPACITY) && handle.top_item()!! == 200,
        "Too many visible rows reject atomically instead of dropping visible content");
    check(@fault_is(draw(&tree,handle,{1000000,20,uint::max,false}),el::CAPACITY),"Overscan expansion uses checked wide arithmetic before bounded materialization");
    check(@fault_is(draw(&tree,handle,{10,0,0,false}),el::INVALID_ELEMENT),"Zero row height rejects at admission");
    check(@fault_is(draw(&tree,handle,{1000000000,1,0,false}),el::INVALID_ELEMENT),"Unaddressable float scroll precision rejects at admission");
    check(@fault_is(draw(&tree,handle,{16777218,1,0,false}),el::INVALID_ELEMENT),"Precision guard rejects a count whose final pair happens to straddle a float rounding boundary");
    check(@fault_is(draw(&tree,handle,{10,1e30,0,false}),el::INVALID_ELEMENT),"Viewport cannot be smaller than the representable scroll step at the model extent");
    handle.scroll_to_top()!!; check(draw(&tree,handle,{0,20,0,false})!! == 0 && !handle.children_count()!! && !handle.visible_items(visible[:0])!!,
        "Empty list materializes no rows and publishes empty geometry");
    tree.close()!!; handle.release()!!; registry.close()!!;
}
fn void? nested_frame(el::Tree* tree, el::ScrollHandle outer, el::ScrollHandle inner)
{
    tree.@frame({10,20,80,60},el::box((el::Key)1,0).column(0,0).scroll_y().track_scroll(outer); el::Frame frame)
    {
        (void)frame.add(frame.root()!,el::box((el::Key)9,100))!;
        el::Node list=frame.uniform_list(frame.root()!,el::box((el::Key)2,60),{1000000,20,1,false},inner)!;
        frame.layout()!;
        frame.@uniform_rows(list; uint index, el::Node row)
        {
            (void)frame.add(row,el::box((el::Key)7,20).bg(ui::rgb(0x123456)).on_click((ui::Action)(index+1)))!;
        }!;
        frame.prepaint()!; frame.paint()!; frame.commit()!;
    }!;
}
fn void? partial_rows(el::Frame frame, el::Node list)
{
    frame.@uniform_rows(list; uint index, el::Node row)
    {
        (void)index; (void)row;
        return ROW_FAILED~;
    }!;
}
fn void nested_and_scope(gpui::App* app)
{
    el::ScrollRegistry registry; registry.init(app)!!;
    el::ScrollHandle outer=registry.create()!!; el::ScrollHandle inner=registry.create()!!;
    el::Tree tree; tree.init(app)!!;
    inner.scroll_to_top_of_item(500000)!!; nested_frame(&tree,outer,inner)!!;
    el::Key[4] path={(el::Key)1,(el::Key)2,(el::Key)500001,(el::Key)7};
    el::ElementId target=tree.find(path[..])!!;
    check(tree.reveal(target,{.y=el::RevealAlign.CENTER})!! == 2,"Nested reveal selects normal and virtual tracked ancestors");
    nested_frame(&tree,outer,inner)!!;
    check(inner.offset()!!.y == 9999980 && outer.offset()!!.y == 100 && inner.child_bounds(500000)!!.y == 40 && tree.hit(20,50)!!.id.equals(target),
        "Inner keyed reveal and outer projection subtract virtual base before publishing shared paint/hit geometry");
    // Catching a row failure must not make an incomplete frame committable.
    tree.@frame({0,0,80,60},el::box((el::Key)1,0).column(0,0); el::Frame frame)
    {
        el::Node list=frame.uniform_list(frame.root()!!,el::box((el::Key)2,60),{100,20,0,false},inner)!!;
        frame.layout()!!;
        check(@fault_is(partial_rows(frame,list),ROW_FAILED),"Callback returns its original failure");
        check(@fault_is(frame.prepaint(),el::WRONG_PHASE),"Caught callback failure cannot publish partial virtual rows");
    }!!;
    check(inner.offset()!!.y == 9999980 && inner.top_item()!! == 499999,"Caught callback abort preserves prior virtual metadata and binding");
    // A stale keyed request from a closed tree is consumed as a diagnostic on
    // rebinding, rather than preventing the replacement tree from publishing.
    inner.reveal(target)!!; tree.close()!!;
    el::Tree replacement; replacement.init(app)!!; (void)draw(&replacement,inner)!!;
    check(!inner.info()!!.pending && inner.info()!!.error == el::STALE_ELEMENT,"Foreign old-tree key cannot redirect a new virtual binding");
    replacement.close()!!; outer.release()!!; inner.release()!!; registry.close()!!;
}
fn void precision_and_nested_lists(gpui::App* app)
{
    el::ScrollRegistry registry; registry.init(app)!!;
    el::ScrollHandle outer=registry.create()!!; el::ScrollHandle first=registry.create()!!; el::ScrollHandle second=registry.create()!!;
    el::Tree tree; tree.init(app)!!;
    outer.set_offset({0,9999990})!!;
    tree.@frame({10,20.25,80,3.5},el::box((el::Key)1,0).column(0,0); el::Frame frame)
    {
        el::Node list=frame.uniform_list(frame.root()!!,el::box((el::Key)2,3.5),{8000000,1.25,0,false},outer)!!;
        frame.layout()!!; uint built=0;
        frame.@uniform_rows(list; uint index, el::Node row)
        {
            (void)index; built++;
            (void)frame.add(row,el::box((el::Key)7,1.25).on_click((ui::Action)built).bg(ui::rgb(0x336699)))!!;
        }!!;
        check(built == 3,"Eight-million-row fractional list materializes three rows");
        frame.prepaint()!!; frame.paint()!!; frame.commit()!!;
    }!!;
    check(outer.child_bounds(7999992)!!.y == 20.25f && outer.child_bounds(7999993)!!.y == 21.5f &&
        tree.hit(20,20.5)!!.action == (ui::Action)1 && tree.hit(20,21.75)!!.action == (ui::Action)2,
        "Subtracting large virtual base before float placement preserves fractional world origin and adjacent row hits");
    outer.scroll_to_bottom()!!;
    (void)draw(&tree,outer,{7999999,1.25,0,false},3.25)!!;
    check(outer.max_offset()!!.y == 9999995 && outer.bottom_item()!! == 7999998,
        "Nonrepresentable exact maximum rounds downward to stay within the model while retaining the last row");
    first.set_offset({0,5000000})!!; second.set_offset({0,7000000})!!;
    outer.scroll_to_top()!!;
    tree.@frame({10,20,80,60},el::box((el::Key)1,0).column(0,0); el::Frame frame)
    {
        el::Node list=frame.uniform_list(frame.root()!!,el::box((el::Key)2,60),{2,30,0,false},outer)!!;
        el::Node[2] inner;
        frame.layout()!!;
        frame.@uniform_rows(list; uint index, el::Node row)
        {
            inner[index]=frame.uniform_list(row,el::box((el::Key)8,30),{1000000,10,0,false},index ? second : first)!!;
        }!!;
        for (uint i=0;i<2;i++)
        {
            frame.@uniform_rows(inner[i]; uint index, el::Node row)
            {
                (void)frame.add(row,el::box((el::Key)7,10).on_click((ui::Action)(index+1)).bg(ui::rgb(0x336699)))!!;
            }!!;
        }
        frame.prepaint()!!; frame.paint()!!; frame.commit()!!;
    }!!;
    check(first.top_item()!! == 500000 && second.top_item()!! == 700000 && first.bounds()!!.y == 20 && second.bounds()!!.y == 50 &&
        tree.hit(20,25)!!.action == (ui::Action)500001 && tree.hit(20,55)!!.action == (ui::Action)700001,
        "Nested virtual lists materialize independently after parent rows with bounded nodes and cumulative rebased clips/hits");
    tree.close()!!; outer.release()!!; first.release()!!; second.release()!!; registry.close()!!;
}
fn void run()
{
    gpui::App app; app.init()!!; ranges_and_identity(&app); rollback_and_flipped(&app); nested_and_scope(&app); precision_and_nested_lists(&app); app.close()!!;
    io::printn("Uniform list V104 checks passed: million-row viewport materialization, scroll/anchors/resize, flipped identity, precision, capacity and transactional rollback");
}
