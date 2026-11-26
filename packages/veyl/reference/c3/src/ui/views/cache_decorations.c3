// Scoped miss-only decoration preparation follows GPUI uniform_list.rs prepaint
// ordering, Zed Industries Apache-2.0, f0d896f2c18a543335eb155f729d36b624695591.
// No callback or phase borrow survives this lexical cached render scope.
module ui::elements;
import ui::views @public,ui;
fn void? prepare_cached_decorations(Frame frame,State* state,uint requested) @private
{
    ui::views::CacheBuildScope* scope=cached_composition(state);if(!scope)return WRONG_PHASE~;
    uint root=scope.root;if(!cache_descendant(state,root,requested))return WRONG_PHASE~;
    validate_cached_materializations(state,root,false)!;
    ui::views::resolve_cache_roots(frame,root)!;
    validate_cached_materializations(state,root,false)!;
    prepare_candidates(frame,root)!;
    for(uint index=root;index<state.node_count;index++)
    {
        if(!cache_descendant(state,root,index))continue;NodeData* node=&state.nodes[index];Slot* slot=&state.candidate[node.id.slot-1];
        slot.scrollable=node.style.scrolls;slot.scroll_max=slot.scrollable?node.scroll_max:0;slot.scroll_min=slot.scrollable?node.scroll_min:0;
        slot.offset=slot.scrollable?clamp_scroll(slot.offset,slot.scroll_min,slot.scroll_max):0;
        slot.scrollable_x=node.style.scrolls_x;slot.scroll_max_x=slot.scrollable_x?node.scroll_max_x:0;slot.scroll_min_x=slot.scrollable_x?node.scroll_min_x:0;
        slot.offset_x=slot.scrollable_x?clamp_scroll(slot.offset_x,slot.scroll_min_x,slot.scroll_max_x):0;
    }
    apply_scroll_requests(frame.tree,root)!;
    // Coverage validation is scoped as well: another composing sibling may
    // have declared, but not yet materialized, its own uniform list.
    for(uint index=root;index<state.node_count;index++)
    {
        if(!cache_descendant(state,root,index))continue;NodeData* node=&state.nodes[index];if(!node.uniform)continue;
        ui::Rect area=content_bounds(node);if(area.width!=node.uniform_plan.viewport.width || area.height!=node.uniform_plan.viewport.height)return LAYOUT_UNSTABLE~;
        uint first;uint end;uniform_range(node.uniform_spec,state.candidate[node.id.slot-1].offset,node.uniform_plan.viewport,&first,&end);
        if(end>first && (first<node.uniform_plan.first || end>node.uniform_plan.end))return LAYOUT_UNSTABLE~;
    }
    state.phase=Phase.PREPAINT;
}
