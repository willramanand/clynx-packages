module variable_pending_checks;
import gpui, ui, ui::list, ownership, std::io, libc;
import ui::elements @public;
alias li=module ui::list;
alias el=module ui::elements;
excuse { SAMPLE_FAILED, ROW_FAILED }
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("VARIABLE PENDING CHECK FAILED: %s",message); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch err=#expression) return err == expected;
    return false;
}
fn void? draw(el::Tree* tree, li::State model, el::ScrollHandle handle, uint target=uint::max,
    float changed=20, bool ready=true, bool commit=true, uint failure=0,
    el::VariableListOptions options={.measuring=el::ListMeasuring.ALL}, float viewport=60, bool cached=false)
{
    tree.@frame({10,20,80,viewport},el::box((el::Key)1,0).column(0,0); el::Frame source)
    {
        el::Node list=source.variable_list(source.root()!,el::box((el::Key)2,viewport),model,handle,options)!;
        source.layout()!;
        if (cached)
        {
            source.@variable_rows(list; uint index, el::Node row)
            { (void)source.add(row,el::box((el::Key)7,index == target ? changed : 20).width(el::px(200)).bg(ui::rgb(0x225588)).on_click((ui::Action)(index+1)))!; }!;
        }
        else
        {
            source.@measured_variable_rows(list; el::Frame frame, uint index, el::Node row)
            {
                bool sample=frame.tree != tree;
                frame.variable_row_ready(row,index != target || ready)!;
                (void)frame.add(row,el::box((el::Key)7,index == target ? changed : 20).width(el::px(200)).bg(ui::rgb(0x225588)).on_click((ui::Action)(index+1)))!;
                if (sample && failure == 1) return SAMPLE_FAILED~;
                if (!sample && failure == 2) return ROW_FAILED~;
            }!;
        }
        source.prepaint()!; source.paint()!; if (commit) source.commit()!;
    }!;
}
fn void anchor_zero_and_settle(gpui::App* app)
{
    li::Registry models; models.init(app)!!; li::State model=models.create(20)!!;
    el::ScrollRegistry scrolls; scrolls.init(app)!!; el::ScrollHandle handle=scrolls.create()!!;
    el::Tree tree; tree.init(app)!!; draw(&tree,model,handle)!!;
    handle.set_offset({0,335})!!; draw(&tree,model,handle)!!;
    li::ItemId logical=model.item(16)!!.id;
    draw(&tree,model,handle,16,0,false)!!;
    el::VariablePending pending=handle.variable_info()!!.pending;
    check(pending.anchor && !pending.end && pending.index == 16 && pending.offset == 15 && handle.offset()!!.y == 335 &&
        handle.max_offset()!!.y == 335 && model.summary()!!.height == 380,
        "Unfinished shrink retains logical anchor and within offset instead of backfilling to natural maximum");
    draw(&tree,model,handle,16,0,false)!!;
    check(handle.variable_info()!!.pending.index == 16 && handle.variable_info()!!.pending.offset == 15 && model.item(16)!!.id.equals(logical),
        "Zero-height anchor survives a subsequent frame even though pixel lookup points at another row");
    draw(&tree,model,handle,16,0,false,true,0,{},0)!!;
    check(handle.variable_info()!!.pending.anchor && handle.variable_info()!!.pending.offset == 15,
        "Zero viewport preserves retained logical intent without fresh visible measurements");
    draw(&tree,model,handle,16,40,true)!!;
    check(!handle.variable_info()!!.pending.anchor && !handle.variable_info()!!.pending.end && handle.offset()!!.y == 335 &&
        handle.max_offset()!!.y == 360 && handle.child_bounds(16)!!.y == 5 && tree.hit(20,25)!!.action == (ui::Action)17,
        "Ready measurement settles retained logical row at the same representable within offset and restores natural range");
    draw(&tree,model,handle,16,0,false)!!; draw(&tree,model,handle,16,10,true)!!;
    check(!handle.variable_info()!!.pending.anchor && handle.offset()!!.y == 330 && handle.top_item()!! == 17,
        "Final shorter ready row clamps saved within offset only when readiness resolves");
    tree.close()!!; model.release()!!; handle.release()!!; scrolls.close()!!; models.close()!!;
}
fn void endpoint_and_live_override(gpui::App* app)
{
    li::Registry models; models.init(app)!!; li::State model=models.create(20)!!;
    el::ScrollRegistry scrolls; scrolls.init(app)!!; el::ScrollHandle handle=scrolls.create()!!;
    el::Tree tree; tree.init(app)!!; el::VariableListOptions wide={.measuring=el::ListMeasuring.ALL,.horizontal=el::ListWidth.UNCONSTRAINED};
    draw(&tree,model,handle,uint::max,20,true,true,0,wide)!!;
    handle.scroll_to_bottom()!!; draw(&tree,model,handle,19,5,false,true,0,wide)!!;
    check(handle.variable_info()!!.pending.end && !handle.variable_info()!!.pending.anchor && handle.info()!!.pending &&
        handle.child_bounds(19)!!.y+handle.child_bounds(19)!!.height == 80,
        "Unfinished end viewport fills with hints while retaining explicit end request");
    (void)tree.scroll_by(20,25,{10,0})!!;
    draw(&tree,model,handle,19,5,false,true,0,wide)!!;
    check(handle.info()!!.pending && handle.variable_info()!!.pending.end && handle.offset()!!.x == 10,
        "Horizontal input preserves vertical pending end intent");
    draw(&tree,model,handle,19,40,true,true,0,wide)!!;
    check(!handle.info()!!.pending && !handle.variable_info()!!.pending.end && handle.offset()!!.y == 360 && handle.bottom_item()!! == 19,
        "Ready end measurement consumes request and publishes final natural end together");
    handle.scroll_to_bottom()!!; draw(&tree,model,handle,19,5,false,true,0,wide)!!;
    float previous=handle.offset()!!.y; (void)tree.scroll_by(20,25,{0,-10})!!;
    check(!handle.info()!!.pending,"Consumed live vertical motion retires matching provisional end request");
    draw(&tree,model,handle,19,5,false,true,0,wide)!!;
    check(handle.offset()!!.y == previous-10 && !handle.variable_info()!!.pending.end,
        "Next frame honors user's new viewport instead of snapping back to old pending end");
    handle.scroll_to_bottom()!!; draw(&tree,model,handle,19,5,false,true,0,wide)!!;
    handle.scroll_to_top()!!; (void)tree.scroll_by(20,25,{0,-5})!!;
    check(handle.info()!!.pending,"A newer explicit request survives cancellation of older provisional intent");
    draw(&tree,model,handle,19,5,false,true,0,wide)!!;
    check(!handle.offset()!!.y && !handle.info()!!.pending,"Newer top request wins after live override");
    handle.scroll_to_bottom()!!; draw(&tree,model,handle,19,5,false,true,0,wide)!!;
    model.splice(20,20,4)!!; draw(&tree,model,handle,19,5,false,true,0,wide)!!;
    check(handle.bottom_item()!! == 23 && !handle.info()!!.pending && !handle.variable_info()!!.pending.end && handle.variable_info()!!.provisional,
        "ALL offscreen provisional item cannot defer a fully ready end viewport after appended rows");
    tree.close()!!; model.release()!!; handle.release()!!; scrolls.close()!!; models.close()!!;
}
fn void failure_rebind_and_cached(gpui::App* app)
{
    li::Registry models; models.init(app)!!; li::State model=models.create(20)!!;
    el::ScrollRegistry scrolls; scrolls.init(app)!!; el::ScrollHandle handle=scrolls.create()!!;
    el::Tree tree; tree.init(app)!!; draw(&tree,model,handle)!!;
    handle.set_offset({0,335})!!; draw(&tree,model,handle)!!; draw(&tree,model,handle,16,0,false)!!;
    ulong revision=model.revision()!!; uint resources=app.live_resources;
    draw(&tree,model,handle,16,40,true,false)!!;
    check(handle.variable_info()!!.pending.anchor && handle.variable_info()!!.pending.offset == 15 && model.revision()!! == revision && handle.offset()!!.y == 335,
        "Painted abort leaves prior pending anchor, cache and offset intact");
    check(@fault_is(draw(&tree,model,handle,16,40,true,true,1),SAMPLE_FAILED) && model.revision()!! == revision && app.live_resources == resources &&
        handle.variable_info()!!.pending.anchor,"Failed sample cannot settle committed anchor");
    check(@fault_is(draw(&tree,model,handle,16,40,true,true,2),ROW_FAILED) && model.revision()!! == revision && handle.variable_info()!!.pending.anchor,
        "Failed actual builder preserves old pending identity after successful private samples");
    tree.close()!!; el::Tree replacement; replacement.init(app)!!; draw(&replacement,model,handle,16,0,false)!!;
    check(handle.variable_info()!!.pending.index == 16 && handle.offset()!!.y == 335,"Detached handle retains copied pending logical identity for compatible rebind");
    draw(&replacement,model,handle,16,0,false,true,0,{},60,true)!!;
    check(handle.variable_info()!!.pending.anchor && !handle.variable_info()!!.provisional,"Cached frame retains unfinished logical intent without claiming fresh provisional sampling");
    li::Size[1] size={{80,40}}; model.cache_measurements(16,size[..])!!;
    draw(&replacement,model,handle,16,40,true,true,0,{},60,true)!!;
    check(!handle.variable_info()!!.pending.anchor && handle.offset()!!.y == 335,"Caller-completed cached dimensions settle retained anchor");
    draw(&replacement,model,handle,16,0,false)!!; model.splice(0,0,1)!!;
    draw(&replacement,model,handle,17,0,false)!!;
    check(handle.variable_info()!!.pending.index == 17 && handle.variable_info()!!.pending.offset == 15 && handle.offset()!!.y == 355,
        "Pending model-local identity maps through insertion before zero-height row");
    model.splice(17,18,0)!!; draw(&replacement,model,handle)!!;
    check(!handle.variable_info()!!.pending.anchor,"Removing held row retires pending identity and chooses a valid replacement anchor");
    model.reset(20)!!; draw(&replacement,model,handle)!!;
    check(!handle.offset()!!.y && !handle.variable_info()!!.pending.anchor,"Reset cannot reuse prior logical pending authority");
    replacement.close()!!; model.release()!!; handle.release()!!; scrolls.close()!!; models.close()!!;
}
fn void input_failure_atomicity(gpui::App* app)
{
    li::Registry models; models.init(app)!!; li::State model=models.create(20)!!;
    el::ScrollRegistry scrolls; scrolls.init(app)!!; el::ScrollHandle handle=scrolls.create()!!;
    el::Tree tree; tree.init(app)!!; draw(&tree,model,handle)!!; handle.scroll_to_bottom()!!; draw(&tree,model,handle,19,5,false)!!;
    el::State* state=el::validate_tree(&tree)!!; ulong generation=state.tracked[0].owner.token.generation;
    float before=handle.offset()!!.y; state.tracked[0].owner.token.generation++;
    check(@fault_is(tree.scroll_by(20,25,{0,-10}),ownership::STALE_HANDLE),"Affected tracked lease validates before input cancels pending intent");
    state.tracked[0].owner.token.generation=generation;
    check(handle.offset()!!.y == before && handle.info()!!.pending && handle.variable_info()!!.pending.end,
        "Failed live-input admission leaves slots, request and pending end unchanged");
    tree.close()!!; model.release()!!; handle.release()!!; scrolls.close()!!; models.close()!!;
}
fn el::ElementId? draw_key(el::Tree* tree, li::State model, el::ScrollHandle handle, bool ready)
{
    el::ElementId result;
    tree.@frame({10,20,80,60},el::box((el::Key)1,0).column(0,0); el::Frame source)
    {
        el::Node list=source.variable_list(source.root()!,el::box((el::Key)2,60),model,handle,{.measuring=el::ListMeasuring.ALL})!;
        el::Node marker; source.layout()!;
        source.@measured_variable_rows(list; el::Frame frame, uint index, el::Node row)
        {
            float height=index == 16 ? 100 : 20;
            frame.variable_row_ready(row,index != 16 || ready)!;
            (void)frame.add(row,el::box((el::Key)7,height).width(el::px(80)).bg(ui::rgb(0x225588)))!;
            if (index == 16)
            {
                el::Node child=frame.add(row,el::box((el::Key)8,2).width(el::px(10)).absolute().top(el::px(98)).on_click((ui::Action)900))!;
                if (frame.tree == tree) marker=child;
            }
        }!;
        source.prepaint()!; if (marker.frame.tree) result=source.id(marker)!;
        source.paint()!; source.commit()!;
    }!;
    return result;
}
fn void keyed_settlement(gpui::App* app)
{
    li::Registry models; models.init(app)!!; li::State model=models.create(20)!!;
    el::ScrollRegistry scrolls; scrolls.init(app)!!; el::ScrollHandle handle=scrolls.create()!!;
    el::Tree tree; tree.init(app)!!; handle.scroll_to_top_of_item(16)!!;
    el::ElementId marker=draw_key(&tree,model,handle,true)!!;
    handle.reveal(marker,{.y=el::RevealAlign.CENTER})!!;
    el::ElementId waiting=draw_key(&tree,model,handle,false)!!;
    check(waiting.equals(marker) && handle.info()!!.pending && handle.variable_info()!!.pending.anchor,
        "Unfinished keyed target retains authority and defers exact child alignment");
    el::ElementId? settled=draw_key(&tree,model,handle,true);
    if (catch err=settled) { check(false,"Ready keyed settlement must cover every adjacent row exposed by exact child alignment"); }
    check(!handle.info()!!.pending && !handle.variable_info()!!.pending.anchor && tree.hit(15,50)!!.action == (ui::Action)900,
        "Ready keyed descendant settles with complete final hit geometry");
    tree.close()!!; model.release()!!; handle.release()!!; scrolls.close()!!; models.close()!!;
}
fn void run()
{
    gpui::App app; app.init()!!; anchor_zero_and_settle(&app); endpoint_and_live_override(&app); failure_rebind_and_cached(&app); input_failure_atomicity(&app); keyed_settlement(&app); app.close()!!;
    io::printn("Variable pending V115 checks passed: provisional logical anchor/zero recovery, end readiness, compatible rebind/cache settlement, live revision overrides and atomic failure rollback");
}
