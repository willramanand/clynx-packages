// Cached fixed/representative uniform list reuse. View range semantics follow
// GPUI view.rs/uniform_list.rs, Zed Industries Apache-2.0, pinned f0d896f2c18a.
// Row builders remain current scoped callbacks on misses, never retained borrows.
module ui::elements;
import ui::views @public,gpui @public,ui;
alias cv=module ui::views;
fn cv::CacheBuildScope* cached_composition(State* state) @private
{
    if(!state.compose_depth)return null;
    uint root=state.compose_stack[state.compose_depth-1].root;
    foreach(sink:state.owner.app.window_sinks)
    {
        if(sink.invalidate!=&cv::cache_invalidates)continue;
        cv::CacheRegistry* registry=sink.state;
        for(cv::CacheBuildScope* scope=registry.building;scope;scope=scope.previous)
        {if(scope.state==state && scope.root==root && state.nodes[root].cache.data==scope.data && scope.data.busy)return scope;}
    }
    return null;
}
fn void? prepare_cached_customs(State* state,uint root) @private
{
    for(uint index=root;index<state.node_count;index++)
    {
        if(!cache_descendant(state,root,index))continue;
        CustomRecord* record=&state.nodes[index].custom;if(!record.payload || record.requested)continue;
        CustomContext context=begin_custom(state,index,CustomStep.REQUEST)!;defer state.custom_busy=false;
        gpui::DependencyReadObserver observer;bool observed=begin_cache_callback(state,index,&observer)!;
        defer end_cache_callback(state,index,&observer,observed)!!;
        if(catch error=record.request(record.payload,context,&record.intrinsic)){state.custom_failed=true;return error~;}
        if(state.compose_failed)return COMPOSITION_FAILED~;if(state.custom_failed)return CUSTOM_FAILED~;
        if(catch error=record.intrinsic.validate()){state.custom_failed=true;return error~;}record.requested=true;
    }
}
fn bool? layout_cached_composition(Frame frame,State* state) @private
{
    cv::CacheBuildScope* scope=cached_composition(state);if(!scope)return false;
    uint root=scope.root;prepare_cached_customs(state,root)!;
    for(uint index=root;index<state.node_count;index++)if(cache_descendant(state,root,index))prepare_node_content(state,index)!;
    solve_frame_subtree(state,root)!;finish_frame_subtree(state,root)!;
    state.phase=Phase.LAYOUT;return true;
}
fn void? validate_cached_materializations(State* state,uint root,bool decorations=true) @private
{
    for(uint index=root;index<state.node_count;index++)
    {
        if(!cache_descendant(state,root,index) || !node_displayed(state,index))continue;NodeData* node=&state.nodes[index];
        if((node.uniform && (!node.uniform_ready || !node.uniform_planned || (node.uniform_measurement.enabled && !node.uniform_measure_ready))) ||
           (node.variable && !node.variable_ready) || (decorations && node.uniform_deco_root && !node.uniform_deco_ready))return WRONG_PHASE~;
    }
}
fn bool cache_scroll_settled(State* state,NodeData* node) @private
{
    if(!node.tracker.registry)return true;
    ScrollData* data=scroll_data(node.tracker)!!;
    if(data.request!=ScrollRequest.NONE && (node.tracker_revision!=data.revision || node.tracker_keep))return false;
    return !node.uniform || (node.uniform_ready && node.uniform_planned && (!node.uniform_measurement.enabled || node.uniform_measure_ready));
}
fn cv::CacheScrollGuard*? capture_cache_scroll(State* state,NodeData* node) @private
{
    if(!node.tracker.registry)return null;ScrollData* data=scroll_data(node.tracker)!;Slot* slot=&state.candidate[node.id.slot-1];
    uint children=node.uniform ? node.uniform_spec.count:0;
    if(!node.uniform)for(uint child=node.first_child;child;child=state.nodes[child-1].next_sibling)children++;
    cv::CacheScrollGuard* result=mem::new(cv::CacheScrollGuard);
    *result={data.revision,node.id,{slot.offset_x,slot.offset},{slot.scroll_min_x,slot.scroll_min},{slot.scroll_max_x,slot.scroll_max},content_bounds(node),children,node.uniform};return result;
}
fn bool same_cache_rect(ui::Rect a,ui::Rect b) @private=>a.x==b.x&&a.y==b.y&&a.width==b.width&&a.height==b.height;
fn bool? cache_scrolls_current(State* state,cv::CacheSnapshot* snapshot) @private
{
    if(!snapshot)return true;
    foreach(&saved:snapshot.nodes)
    {
        if(!saved.scroll)continue;cv::CacheScrollGuard* guard=saved.scroll;
        ScrollHandle owner=saved.description.value.tracker;ScrollData* data=scroll_data(owner)!;
        if(data.bound_tree!=state.owner || !data.binding.equals(guard.binding) || data.revision!=guard.revision || data.request!=ScrollRequest.NONE || data.geometry_stale || data.uniform!=guard.uniform)return false;
        ScrollSnapshot info=owner.info()!;
        if(info.offset.x!=guard.offset.x || info.offset.y!=guard.offset.y || info.minimum.x!=guard.minimum.x || info.minimum.y!=guard.minimum.y || info.maximum.x!=guard.maximum.x || info.maximum.y!=guard.maximum.y || info.children!=guard.children || !same_cache_rect(data.viewport,guard.viewport))return false;
    }
    return true;
}
