module ui::elements;
import ui::list @public,ui::list::callbacks @public,ownership::lease @public,ownership,gpui;
alias lcb=module ui::list::callbacks;
struct ListWheelEntry @private
{ui::list::State model;lcb::ScrollHandler handler;ScrollData* scroll;lcb::ScrollEvent event;bool stop_tail;}
// One entry per scroll region on the target's ancestor chain, which is at most
// one region per path level.
const WHEEL_BATCH_LIMIT = DEPTH;
struct ListWheelBatch @private {ListWheelEntry[WHEEL_BATCH_LIMIT] entries;uint count;ScrollData*[WHEEL_BATCH_LIMIT] touched;uint touched_count;}
fn bool? list_callbacks_busy(Tree* tree) @private
{
    if(tree.state.tracked_count>tree.state.limits.nodes)return INVALID_ELEMENT~;
    foreach(tracked:tree.state.tracked[:tree.state.tracked_count])if(scroll_data(tracked.owner)!.list_callback_busy)return true;
    return false;
}
fn void ListWheelBatch.dispose(&self)
{foreach(&entry:self.entries[:self.count]){entry.handler.dispose();entry.model.release()!!;}*self={};}
fn uint list_event_end(ui::list::Data* model,ui::list::Position top,float height) @private
{
    double goal=variable_prefix(model,top.index)+top.offset+height;
    // SumTree Height/Bias::Left: the boundary row is the one ending at goal.
    // A cursor already at end yields count+1 in the pinned source.
    for(uint i=top.index;i<model.count;i++)if(variable_prefix(model,i+1)>=goal)return i+1;
    return model.count+1;
}
fn void? list_wheel_plan(ListWheelBatch* batch,Tree* tree,ScrollRegion region,double delta,float next,bool* permitted) @private
{
    if(!delta)return;
    foreach(tracked:tree.state.tracked[:tree.state.tracked_count])
    {
        if(!tracked.id.equals(region.id))continue;
        ScrollData* scroll=scroll_data(tracked.owner)!;
        if(!scroll.variable || !scroll.variable_model.registry)return;
        ui::list::State? upgrade=scroll.variable_model.upgrade();
        if(catch error=upgrade){if(error==ownership::STALE_HANDLE || error==ui::list::REGISTRY_CLOSED)return;return error~;}
        ui::list::State model=upgrade;defer catch model.release()!!;
        ui::list::Resource* resource=lease::access{ui::list::Resource}(model.token)!;
        if(resource.delivering || scroll.list_callback_busy)return lcb::HANDLER_BUSY~;
        if(resource.captured)return FRAME_BUSY~;
        // Source reset suppresses wheel callbacks until a new paint snapshot.
        if(resource.data.reset_revision!=scroll.variable_data.reset_revision){*permitted=false;model.release()!;return;}
        if(batch.touched_count==WHEEL_BATCH_LIMIT)return CAPACITY~;
        batch.touched[batch.touched_count++]=scroll;
        if(!resource.scroll.value.registry){model.release()!;return;}
        lcb::Data* callback=lcb::handler_data(resource.scroll.value)!;
        if(callback.registry.running || callback.registry.cleanup)return lcb::HANDLER_BUSY~;
        ulong needed=1;
        foreach(entry:batch.entries[:batch.count])if(entry.handler.value.registry==callback.registry)needed++;
        if(callback.registry.serial>ulong::max-needed)return gpui::GENERATION_EXHAUSTED~;
        if(tree.app.global_mutating)return gpui::GLOBAL_BUSY~;
        if(batch.count==WHEEL_BATCH_LIMIT)return CAPACITY~;
        ui::list::Position top;
        // The source handler closes over the actual prepaint offset, rather
        // than its mutable logical anchor (notably Bottom's count sentinel).
        double pixels=(double)scroll.snapshot.offset.y-scroll.variable_behavior.bottom_shift;
        top.index=variable_at(scroll.variable_data,pixels);
        top.offset=top.index==scroll.variable_data.count ? 0:pixels-variable_prefix(scroll.variable_data,top.index);
        lcb::ScrollHandler pin=resource.scroll.clone()!;defer catch pin.dispose();
        Slot* slot=resolve(tree,region.id)!;
        lcb::ScrollEvent event={top.index,list_event_end(scroll.variable_data,top,scroll.list_bounds.height),resource.data.count,
            !(scroll.list_alignment==ListAlignment.BOTTOM && next==slot.scroll_max),scroll.variable_behavior.following && delta>=0};
        batch.entries[batch.count++]={model.take(),pin.take(),scroll,event,delta<0};return;
    }
}
fn void list_wheel_busy(ListWheelBatch* batch,bool busy) @private
{
    foreach(&entry:batch.entries[:batch.count])
    {lease::access{ui::list::Resource}(entry.model.token)!!.delivering=busy;entry.scroll.list_callback_busy=busy;}
}
fn void? list_wheel_deliver(ListWheelBatch* batch) @private
{
    foreach(scroll:batch.touched[:batch.touched_count])
    {
        scroll.list_reveal_anchor_known=false;
        if(scroll.list_source_request){scroll.request=ScrollRequest.NONE;scroll.list_source_request=false;}
    }
    list_wheel_busy(batch,true);defer list_wheel_busy(batch,false);
    foreach(&entry:batch.entries[:batch.count])
    {
        if(entry.stop_tail)entry.scroll.variable_behavior.following=false;
        if(entry.scroll.list_alignment==ListAlignment.BOTTOM)entry.scroll.variable_behavior.bottom_anchor=!entry.event.is_scrolled;
        (void)lcb::invoke(entry.handler.value,entry.event)!;
    }
}
