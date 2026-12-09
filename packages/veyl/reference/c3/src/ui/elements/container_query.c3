// Behavioral adaptation of Zed Industries' ContainerQuery (Apache-2.0), pinned
// crates/gpui/src/elements/container_query.rs. The assigned border box is known
// before the callback builds its single independently laid-out content root.
module ui::elements;
import ui,gpui @public;
import ui::views @public;

// Frame.layout exposes the query's assigned box only. Its content is created
// once by Frame.prepaint, after final owner/cache/list sizing has settled.
struct ContainerQueryContext { CustomContext scope; }
fn Element container_query(Key key) => box(key,0).width(percent(1)).height(percent(1)).column(0,0);
fn ui::Rect? ContainerQueryContext.bounds(self)
{
    if(self.scope.step!=CustomStep.POST_LAYOUT)return STALE_CUSTOM_SCOPE~;
    return self.scope.bounds();
}
fn bool? ContainerQueryContext.is_measurement(self) => self.scope.is_measurement();
macro void? ContainerQueryContext.@children(self; @body(ComposeContext builder))
{
    (void)self.bounds()!;
    self.scope.@children(;ComposeContext builder){@body(builder);}!;
}
fn void? finish_container_query(State* state,uint index) @private
{
    NodeData* node=&state.nodes[index];CustomRecord* record=&node.custom;
    if(!record.post_layout || state.measurement || !state.query_materializing)return;
    if(!record.post_laid_out)
    {
        if(node.first_child)return CUSTOM_INVALID~;
        CustomContext context=begin_custom(state,index,CustomStep.POST_LAYOUT)!;
        uint start=state.node_count;
        {
            defer state.custom_busy=false;
            gpui::DependencyReadObserver observer;bool observed=begin_cache_callback(state,index,&observer)!;
            defer end_cache_callback(state,index,&observer,observed)!!;
            if(catch err=record.post_layout(record.payload,context)){state.custom_failed=true;return err~;}
        }
        if(state.custom_failed)return CUSTOM_FAILED~;
        if(state.compose_failed)return COMPOSITION_FAILED~;
        if(!node.first_child || node.first_child!=node.last_child){state.custom_failed=true;return CUSTOM_INVALID~;}
        prepare_customs(state)!;
        for(uint child=start;child<state.node_count;child++)prepare_node_content(state,child)!;
        record.post_laid_out=true;
    }
    // Parent solves never visit this subtree. Only the assigned definite space
    // is offered to its authored root; intrinsic content cannot resize siblings.
    uint child=node.first_child-1;
    solve_frame_subtree(state,child,false,true,node.bounds)!;
}
// GPUI invokes its FnOnce at prepaint, after list sizing and other provisional
// layout passes. Keep that timing: measurement frames never build query content.
fn void? materialize_container_queries(State* state) @private
{
    foreach (index,&node:state.nodes[:state.node_count])if(node_displayed(state,(uint)index) && node.uniform_deco_root && !node.uniform_deco_ready)return;
    Phase prior=state.phase;state.phase=Phase.BUILD;state.query_materializing=true;
    defer {state.phase=prior;state.query_materializing=false;}
    // Every pass that continues admitted a node, so node capacity bounds the passes.
    for(uint pass=0;pass<state.limits.nodes;pass++)
    {
        uint count=state.node_count;
        for(uint index=0;index<state.node_count;index++)
        {
            CustomRecord* record=&state.nodes[index].custom;
            if(record.post_layout && !record.post_laid_out)finish_frame_subtree(state,index)!;
        }
        ui::views::resolve_cache_roots({state.owner,state.epoch})!;
        if(state.node_count==count)return;
    }
    return CAPACITY~;
}
