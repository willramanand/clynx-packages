// Original C3 adaptation of GPUI provisional logical anchor/end intent.
// Zed f0d896f2c18a543335eb155f729d36b624695591, elements/list.rs,
// blob 070d4b081eadd13fde1726792b01d557f1964653. No Rust source copied.
module ui::elements;
import ui::list @public, std::math;

fn float variable_limit(NodeData* node, double height, float viewport) @private
{
    float natural=uniform_max(height-viewport);
    if (!node.variable_pending.anchor) return natural;
    float held=uniform_max(math::min(height,math::max(0.0,node.variable_hold)));
    return math::max(natural,held);
}
fn uint hold_variable(NodeData* node, uint index, double within, double* desired) @private
{
    node.variable_pending={true,false,index,within};
    *desired=variable_prefix(node.variable_capture.data,index)+within;
    return node.variable_capture.data.count;
}
fn bool variable_unready(NodeData* node, uint index) @private => node.variable_capture.provisional_rows[index];

fn void expand_variable_key(NodeData* node, ScrollData* scroll, UniformPlan* plan) @private
{
    if (node.variable_pending.anchor || node.variable_pending.end || node.tracker_error) return;
    if (!scroll.bound_tree) return;
    Path*? target=resolve_path(scroll.bound_tree,scroll.target);
    if (catch target) return;
    Path* path=target; ui::list::Data* data=node.variable_capture.data;
    if (path.depth < node.path.depth+2 || !path_ancestor(&node.path,path) || path.keys[node.path.depth] != (Key)data.identity) return;
    uint index=variable_find(data,(ulong)path.keys[node.path.depth+1]); if (index == data.count) return;
    double top=variable_prefix(data,index); double bottom=top+data.items[index].size.height;
    double start=math::max(0.0,top-plan.viewport.height-node.variable_options.overdraw);
    uint first; uint end;
    variable_range(data,start,bottom+(double)plan.viewport.height+node.variable_options.overdraw-start,&first,&end);
    plan.first=math::min(plan.first,first); plan.end=math::max(plan.end,end);
}

fn bool cached_unready(ui::list::Data* data, VariableAnchor anchor, float viewport) @private
{
    uint first=anchor.index; uint end=anchor.index; double after=-anchor.within; double before=0;
    if (first < data.count && !data.items[first].measured) return true;
    while (end < data.count && after < viewport)
    {
        if (!data.items[end].measured) return true;
        after+=data.items[end++].size.height;
    }
    double leading=math::max(0.0,-anchor.within);
    if (after < viewport) leading+=viewport-after;
    while (first && before < leading)
    {
        if (!data.items[first-1].measured) return true;
        before+=data.items[--first].size.height;
    }
    return false;
}
fn void? prepare_cached_pending(Frame frame, Node list) @private
{
    NodeData* node=validate_node(frame,list)!; ScrollData* scroll=scroll_data(node.tracker)!;
    ui::list::Data* data=node.variable_capture.data;
    if (!scroll.variable_data || scroll.variable_data.identity != data.identity || scroll.variable_data.reset_revision != data.reset_revision) return;
    float current=node.tracker.info()!.offset.y;
    if (current != scroll.snapshot.offset.y) return;
    if (scroll.request != ScrollRequest.NONE && scroll.revision != scroll.variable_pending_revision &&
        !(scroll.request == ScrollRequest.ANCHOR && scroll.anchor_axis == ScrollAxis.HORIZONTAL)) return;
    bool retained; VariableAnchor anchor=variable_logical_seed(node,scroll,current,&retained);
    if (retained && cached_unready(data,anchor,content_bounds(node).height))
    {
        node.variable_pending={true,false,anchor.index,anchor.within};
        node.variable_hold=variable_prefix(data,anchor.index)+anchor.within;
    }
    else if (scroll.variable_pending.end && cached_unready(data,{data.count,0},content_bounds(node).height))
    {
        node.variable_pending={false,true,data.count,0};
        node.variable_hold=math::max(0.0,data.tree[1].summary.height-content_bounds(node).height);
    }
    node.scroll_max=variable_limit(node,data.tree[1].summary.height,content_bounds(node).height);
}

// Called only after numeric routing validates every committed scroll chain.
// Validate affected resource leases before mutating any pending intent.
fn void? cancel_variable_pending(Tree* tree, bool[] changed, float[] y) @private
{
    State* state=tree.state;
    if (state.tracked_count > state.limits.nodes) return INVALID_ELEMENT~;
    for (uint i=0;i<state.tracked_count;i++)
    {
        TrackedScroll tracked=state.tracked[i];
        if (!tracked.id.slot || tracked.id.slot > changed.len || tracked.id.slot > y.len) return INVALID_ELEMENT~;
        uint slot=tracked.id.slot-1;
        if (changed[slot] && y[slot] != state.slots[slot].offset) (void)scroll_data(tracked.owner)!;
    }
    for (uint i=0;i<state.tracked_count;i++)
    {
        TrackedScroll tracked=state.tracked[i]; uint slot=tracked.id.slot-1;
        if (!changed[slot] || y[slot] == state.slots[slot].offset) continue;
        ScrollData* data=scroll_data(tracked.owner)!!;
        if (data.variable_pending_revision && data.revision == data.variable_pending_revision) data.request=ScrollRequest.NONE;
        data.variable_pending={}; data.variable_pending_revision=0;
        data.variable_behavior.proportional=false;
        if(y[slot]<state.slots[slot].offset){data.variable_behavior.following=false;data.variable_behavior.bottom_anchor=false;}
    }
}
