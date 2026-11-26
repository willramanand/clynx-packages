// Replayed pixels skip paint work, not the current dispatch-tree registration.
// Source GPUI view.rs::reuse_prepaint/reuse_paint, Zed Industries, Apache-2.0,
// f0d896f2c18a543335eb155f729d36b624695591. All owner banks are freshly admitted
// from checked descriptions before this walk; no saved bank/index is reused.
module ui::elements;
fn void replay_cache_metadata(State* state,uint index) @private
{
    NodeData* node=&state.nodes[index];
    if(!node_displayed(state,index) || !node_visible(state,index))return;
    if(node.deferred.enabled && !node.deferred.painting)return;
    // Match paint_node's clipped subtree cutoff and exact child traversal.
    if(!node.clip_bounds.width || !node.clip_bounds.height)return;
    paint_listeners(state,index);
    register_tab_node(state,index);
    for(uint child=node.first_child;child;child=state.nodes[child-1].next_sibling)
    {if(!state.nodes[child-1].uniform_deco_group)replay_cache_metadata(state,child-1);}
    for(uint child=node.first_child;child;child=state.nodes[child-1].next_sibling)
    {if(state.nodes[child-1].uniform_deco_group)replay_cache_metadata(state,child-1);}
}
