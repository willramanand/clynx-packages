module ui::elements;
import ui, std::math;
fn ScrollInfo? Tree.scroll_info(&self, ElementId id)
{
    Slot* slot=resolve(self,id)!;
    if (!slot.scrollable) return NOT_SCROLLABLE~;
    return {slot.offset,slot.scroll_max,slot.scroll_min};
}
fn ScrollInfo? Tree.scroll_info_x(&self, ElementId id)
{
    Slot* slot=resolve(self,id)!;
    if (!slot.scrollable_x) return NOT_SCROLLABLE~;
    return {slot.offset_x,slot.scroll_max_x,slot.scroll_min_x};
}
fn double scroll_step(float current, float min, float max, double remaining, float* next) @private
{
    double value=(double)current+remaining;
    if (value < min) value=min;
    if (value > max) value=max;
    *next=(float)value;
    double moved=(double)*next-current;
    // Float storage may round up a small step. Never reverse the residual sign.
    if ((remaining > 0 && moved > remaining) || (remaining < 0 && moved < remaining)) moved=remaining;
    return moved;
}
// Positive x/y pixels move content left/up. Both axes complete before geometry
// becomes stale; disabled/saturated axes pass their residual to ancestors.
fn ScrollResult2D? Tree.scroll_by(&self, float x, float y, ScrollDelta delta)
{
    State* state=validate_tree(self)!;
    if (state.active) return FRAME_BUSY~;
    if(list_callbacks_busy(self)!)return ui::list::callbacks::HANDLER_BUSY~;
    if (!math::is_finite(x) || !math::is_finite(y) || !math::is_finite(delta.x) || !math::is_finite(delta.y)) return INVALID_ELEMENT~;
    if (state.layout_dirty) return STALE_LAYOUT~;
    if (state.scroll_count > state.limits.nodes) return INVALID_ELEMENT~;
    uint target=0; uint paint_order=0;
    HitTestRecord* blocking=scroll_hit_test(state,x,y); bool occlusion=blocking!=null;
    for (uint i=0;i<state.scroll_count;i++)
    {
        ScrollRegion region=state.scroll_regions[i];
        if (region.bounds.contains(x,y) && (!occlusion || scroll_region_reached(blocking,state,region.id)) && (!target || region.paint_order>=paint_order))
        { target=i+1; paint_order=region.paint_order; }
    }
    double remaining_x=delta.x; double remaining_y=delta.y;
    double consumed_x=0; double consumed_y=0;
    // Slot-indexed scratch; nested scroll_by from list callbacks runs only after
    // the last read below.
    uint slots=state.slot_capacity;
    float[] offsets_x=state.scroll_offset_x[:slots]; float[] offsets_y=state.scroll_offset_y[:slots];
    bool[] changed=state.scroll_changed[:slots]; @stable_clear(changed,slots);
    uint callback_guard=64;
    defer {if(callback_guard<64)leave_listener_tree(callback_guard);}
    ListWheelBatch* callbacks=mem::new(ListWheelBatch);defer {callbacks.dispose();mem::free(callbacks);}
    while (target && (remaining_x || remaining_y))
    {
        if (target > state.scroll_count) return INVALID_ELEMENT~;
        ScrollRegion region=state.scroll_regions[target-1];
        // Published parents always precede children. Reject corrupted chains
        // before any candidate offsets can reach the committed slots.
        if (region.parent >= target) return INVALID_ELEMENT~;
        Slot* slot=resolve(self,region.id)!; uint index=region.id.slot-1;
        if (changed[index]) return INVALID_ELEMENT~;
        changed[index]=true; offsets_x[index]=slot.offset_x; offsets_y[index]=slot.offset;
        if (slot.scrollable_x && remaining_x)
        {
            double moved=scroll_step(slot.offset_x,slot.scroll_min_x,slot.scroll_max_x,remaining_x,&offsets_x[index]);
            consumed_x+=moved; remaining_x-=moved;
        }
        if (slot.scrollable && remaining_y)
        {
            double moved=scroll_step(slot.offset,slot.scroll_min,slot.scroll_max,remaining_y,&offsets_y[index]);
            bool permitted=true;list_wheel_plan(callbacks,self,region,remaining_y,offsets_y[index],&permitted)!;
            if(!permitted){offsets_y[index]=slot.offset;moved=0;}
            consumed_y+=moved; remaining_y-=moved;
        }
        target=region.parent;
    }
    if(callbacks.count && !listener_tree_busy(self))callback_guard=enter_listener_tree(self)!;
    if(consumed_x || consumed_y || callbacks.count || callbacks.touched_count)self.app.invalidate()!;
    if (consumed_x || consumed_y)
    {
        if (consumed_y) cancel_variable_pending(self,changed,offsets_y)!;
        foreach (i,value : changed)
        {
            if (!value) continue;
            state.slots[i].offset_x=offsets_x[i]; state.slots[i].offset=offsets_y[i];
        }
        retire_chords(state); state.layout_dirty=true;
        state.armed={}; state.armed_action=(ui::Action)0; state.key_arm={};
    }
    list_wheel_deliver(callbacks)!;
    return {{(float)consumed_x,(float)consumed_y},{(float)remaining_x,(float)remaining_y}};
}
fn ScrollResult? Tree.scroll(&self, float x, float y, float delta)
{
    ScrollResult2D result=self.scroll_by(x,y,{0,delta})!;
    return {result.consumed.y,result.remaining.y};
}
fn ScrollResult? Tree.scroll_horizontal(&self, float x, float y, float delta)
{
    ScrollResult2D result=self.scroll_by(x,y,{delta,0})!;
    return {result.consumed.x,result.remaining.x};
}
// Pinned should_handle_scroll: a BLOCK_MOUSE hitbox in front hides scroll
// containers behind it; BLOCK_MOUSE_EXCEPT_SCROLL does not.
fn HitTestRecord* scroll_hit_test(State* state, float x, float y) @private
{
    if (!state.hitboxes) return null;
    HitTestRecord* out=&state.hitboxes.query_test;
    hit_test(state.hitboxes.current[:state.hitboxes.current_count],x,y,out);
    return out;
}
fn bool scroll_region_reached(HitTestRecord* test, State* state, ElementId id) @private
{
    Hitbox? box=committed_hitbox(state,id);
    if (catch box) return true;
    return test_contains(test,box.id);
}
