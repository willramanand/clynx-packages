// Selected deferred.rs/window.rs queue ordering, Zed Industries, Apache-2.0,
// f0d896f2c18a543335eb155f729d36b624695591. No additional subtree owners.
module ui::elements;
import ui,std::math,gpui @public;
excuse { DEFERRED_CYCLE }
const DEFERRED_DEPTH_LIMIT=10;
struct DeferredOptions { uint priority; ui::Rect clip; bool has_clip; }
struct DeferredRecord @private
{
    DeferredOptions options; ScrollDelta shift;
    uint scroll_parent,prepaint_order;
    bool enabled,captured,visiting,prepared,painting;
}
fn void? Frame.defer_draw(self,Node node,DeferredOptions options={})
{
    State* state=require_phase(self,Phase.BUILD)!;
    NodeData* data=validate_node(self,node)!;
    confine_tooltip(state,node.index)!;
    if (!node.index || (options.has_clip && !finite_rect(options.clip))) return INVALID_ELEMENT~;
    data.deferred={.options=options,.enabled=true};
}
fn void? ComposeContext.defer_draw(self,Node node,DeferredOptions options={})
{ (void)compose_scope(self)!; self.frame.defer_draw(node,options)!; }
fn bool? capture_deferred_region(State* state,uint index,ScrollDelta shift,ui::Rect inherited,uint scroll_parent) @private
{
    DeferredRecord* entry=&state.nodes[index].deferred;
    if (!entry.enabled || entry.visiting) return false;
    if (entry.captured) return DEFERRED_CYCLE~;
    if(state.drag_preview_root==index+1){
        shift={state.nodes[index].layout_bounds.x-state.drag_preview_position.x,state.nodes[index].layout_bounds.y-state.drag_preview_position.y};scroll_parent=0;
    }
    entry.shift=shift; entry.scroll_parent=scroll_parent; entry.captured=true; return true;
}
fn uint deferred_round(State* state,uint[] output,bool captured_only=true,int layer=-1) @private
{
    uint count=0;
    foreach (index,&node : state.nodes[:state.node_count])
    {
        if (!node_displayed(state,(uint)index)) continue;
        if (!node.deferred.enabled || (captured_only && (!node.deferred.captured || node.deferred.prepared))) continue;
        bool terminal=terminal_drag_node(state,(uint)index);if(layer>=0&&terminal!=(bool)layer)continue;
        uint at=count;
        while(at){
            bool prior=terminal_drag_node(state,output[at-1]);
            if(!((prior&&!terminal)||(prior==terminal&&state.nodes[output[at-1]].deferred.options.priority>node.deferred.options.priority)))break;
            output[at]=output[at-1];at--;
        }
        output[at]=(uint)index; count++;
    }
    return count;
}
fn void? prepare_deferred_regions(State* state) @private
{
    uint order=0;
    for(int layer=0;layer<2;layer++){
      for (uint depth=0;depth<DEFERRED_DEPTH_LIMIT;depth++)
      {
        uint[] pending=state.scratch_order; uint count=deferred_round(state,pending,true,layer);
        if (!count) break;
        foreach (index : pending[:count])
        {
            DeferredRecord* entry=&state.nodes[index].deferred;
            if (entry.prepared || !entry.captured) return DEFERRED_CYCLE~;
            entry.visiting=true;
            ui::Rect clip=entry.options.has_clip ? state.nodes[0].layout_bounds.intersection(entry.options.clip)! : state.nodes[0].layout_bounds;
            defer entry.visiting=false;
            prepare_regions(state,index,entry.shift,clip,entry.scroll_parent)!;
            entry.prepaint_order=++order; entry.prepared=true;
        }
      }
      if(deferred_round(state,state.scratch_order,true,layer))return CAPACITY~;
    }
}
fn uint deferred_paint_rank(State* state,ElementId id,uint[] sorted) @private
{
    for (uint index=0;index<state.node_count;index++)
    {
        if (!state.nodes[index].id.equals(id)) continue;
        uint owner=deferred_owner(state,index);
        if (!owner) return 0;
        foreach (rank,root : sorted) if (root+1==owner) return (uint)rank+1;
    }
    return 0;
}
fn void order_deferred_hits(State* state) @private
{
    uint[] sorted=state.scratch_order; uint count=deferred_round(state,sorted,false);
    if (!count) return;
    // Keep logical parent indices intact; only target selection uses paint rank.
    foreach (&region : state.candidate_scroll_regions[:state.candidate_scroll_count])
        region.paint_order=deferred_paint_rank(state,region.id,sorted[:count]);
    for (uint i=1;i<state.candidate_hit_count;i++)
    {
        Hit next=state.candidate_hits[i]; uint rank=deferred_paint_rank(state,next.id,sorted[:count]); uint at=i;
        while (at && deferred_paint_rank(state,state.candidate_hits[at-1].id,sorted[:count])>rank)
        { state.candidate_hits[at]=state.candidate_hits[at-1]; at--; }
        state.candidate_hits[at]=next;
    }
}
fn uint deferred_owner(State* state,uint index) @private
{
    uint owner=0; uint depth=0;
    foreach (candidate,&node : state.nodes[:state.node_count])
    {
        if (!node.deferred.enabled) continue;
        if (((uint)candidate==index || path_ancestor(&node.path,&state.nodes[index].path)) && node.path.depth>depth)
        { owner=(uint)candidate+1; depth=node.path.depth; }
    }
    return owner;
}
fn void? prepaint_deferred_customs(State* state) @private
{
    bool has_deferred=false;
    foreach (&node : state.nodes[:state.node_count]) if (node.deferred.enabled) has_deferred=true;
    if (!has_deferred) { prepaint_customs(state)!; return; }
    foreach (index,&node : state.nodes[:state.node_count]) if (node_displayed(state,(uint)index) && node.uniform_deco_root && !node.uniform_deco_ready) return;
    // Nodes appended by prepaint callbacks keep owner 0, as the old zeroed local did.
    uint[] owners=state.scratch_index; @stable_clear(owners,owners.len); uint last_order=0;
    for (uint index=0;index<state.node_count;index++)
    {
        owners[index]=deferred_owner(state,index);
        if (state.nodes[index].deferred.enabled) last_order=math::max(last_order,state.nodes[index].deferred.prepaint_order);
    }
    for (uint order=0;order<=last_order;order++)
    {
        for (uint index=0;index<state.node_count;index++)
        {
            uint owner=state.scratch_index[index];
            if ((!owner && order) || (owner && state.nodes[owner-1].deferred.prepaint_order!=order)) continue;
            CustomRecord* record=&state.nodes[index].custom;
            if (!record.payload || record.prepainted) continue;
            if (!node_displayed(state,index)) continue;
            if (!record.requested) return WRONG_PHASE~;
            CustomContext context=begin_custom(state,index,CustomStep.PREPAINT)!;
            defer state.custom_busy=false;
            gpui::DependencyReadObserver observer;bool observed=begin_cache_callback(state,index,&observer)!;
            defer end_cache_callback(state,index,&observer,observed)!!;
            if (catch err=record.prepaint(record.payload,context)) { state.custom_failed=true; return err~; }
            record.prepainted=true;
        }
    }
}
fn void? paint_deferred_nodes(State* state) @private
{
    // Dedicated buffer: paint callbacks run while it is iterated.
    uint[] pending=state.scratch_paint; uint count=deferred_round(state,pending,false);
    foreach (index : pending[:count])
    {
        DeferredRecord* entry=&state.nodes[index].deferred;
        if (!entry.prepared || entry.painting) return DEFERRED_CYCLE~;
        entry.painting=true; defer entry.painting=false;
        paint_node(state,index,ancestor_opacity(state,index))!;
    }
}
