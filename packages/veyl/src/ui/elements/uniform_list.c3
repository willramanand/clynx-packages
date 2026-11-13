// Original C3 behavioral adaptation of GPUI's uniform-list range selection.
// Zed f0d896f2c18a543335eb155f729d36b624695591:
// crates/gpui/src/elements/uniform_list.rs, blob ad31cda493de9cbd6b7bc9a8bca60fa7288ac48e.
// Fixed caller-supplied or representative measured heights; keyed decorations.
module ui::elements;
import ui, std::math;

struct UniformListSpec { uint count; float item_height; uint overscan; bool flipped; }
struct UniformListInfo { UniformListSpec spec; uint first, end; UniformListMeasurement measurement; UniformListOptions options; float content_width; } // physical half-open rendered range
struct UniformPlan @private
{
    ui::Rect viewport;
    ScrollDelta offset;
    uint first, end;
    double base;
}
fn double uniform_extent(UniformListSpec spec) @private => (double)spec.count*spec.item_height;
fn uint uniform_logical(UniformListSpec spec, uint physical) @private => spec.flipped ? spec.count-1-physical : physical;
fn uint uniform_physical(UniformListSpec spec, uint logical) @private => spec.flipped ? spec.count-1-logical : logical;
// The greatest nonnegative float <= a checked finite positive double. Rounding
// the last offset upward can otherwise put a tiny viewport beyond content.
fn float uniform_max(double value) @private
{
    if (value <= 0) return 0;
    float result=(float)value;
    if ((double)result > value) result=bitcast(bitcast(result,uint)-1,float);
    return result;
}
fn void uniform_range(UniformListSpec spec, double offset, ui::Rect viewport, uint* first, uint* end) @private
{
    *first=0; *end=0;
    if (!spec.count || viewport.height <= 0 || viewport.width <= 0) return;
    double start=(offset/(double)spec.item_height).floor();
    *first=start >= spec.count ? spec.count : (uint)start;
    // Work relative to the first row before adding a small viewport extent.
    double within=offset-(double)*first*spec.item_height;
    double stop=(double)*first+((within+(double)viewport.height)/(double)spec.item_height).ceil();
    *end=stop >= spec.count ? spec.count : (uint)stop;
}
fn bool valid_uniform_spec(UniformListSpec spec) @private
{
    double extent=uniform_extent(spec);
    return math::is_finite(spec.item_height) && spec.item_height > 0 && math::is_finite(extent) && extent <= (double)math::FLOAT_MAX &&
        (spec.count <= 1 || (double)((float)extent).nexthigher()-(double)(float)extent <= spec.item_height);
}
fn Node? admit_uniform(Frame frame, Node parent, Element description, UniformListSpec spec, ScrollHandle handle, UniformListMeasurement measurement={}, UniformListOptions options={}) @private
{
    refuse_in_tooltip(require_phase(frame,Phase.BUILD)!)!;
    if (!valid_uniform_options(options) || (!measurement.enabled && !valid_uniform_spec(spec)) ||
        description.text.len || description.has_image || description.has_tracker || description.editable) return INVALID_ELEMENT~;
    description=description.column(description.padding,0).no_wrap().scroll_y().track_scroll(handle);
    description.scrolls_x=options.horizontal == UniformWidth.UNCONSTRAINED;
    Node result=frame.add(parent,description)!;
    NodeData* node=validate_node(frame,result)!;
    node.uniform=true; node.uniform_spec=spec; node.uniform_measurement=measurement;
    node.uniform_options=options;
    return result;
}
fn Node? Frame.uniform_list(self, Node parent, Element description, UniformListSpec spec, ScrollHandle handle, UniformListOptions options={}) => admit_uniform(self,parent,description,spec,handle,{},options);
fn void? layout_uniform(State* state, uint index, ui::Rect area) @private
{
    NodeData* parent=&state.nodes[index]; UniformListSpec spec=parent.uniform_spec;
    parent.scroll_min=0; parent.scroll_max=uniform_max(uniform_extent(spec)-area.height);
    if (area.height > 0 && (double)parent.scroll_max.nexthigher()-(double)parent.scroll_max > area.height) return INVALID_ELEMENT~;
    parent.uniform_content_width=uniform_row_width(parent,area);
    parent.scroll_min_x=0; parent.scroll_max_x=uniform_max((double)parent.uniform_content_width-area.width);
    if (area.width > 0 && (double)parent.scroll_max_x.nexthigher()-(double)parent.scroll_max_x > area.width) return INVALID_ELEMENT~;
    for (uint child=parent.first_child;child;child=state.nodes[child-1].next_sibling)
    {
        NodeData* node=&state.nodes[child-1];
        if (node.uniform_deco_group)
        {
            node.bounds=area; node.layout_bounds=area; layout_children(state,child-1)!;
            continue;
        }
        double y=(double)area.y+((double)node.uniform_physical-parent.uniform_plan.first)*spec.item_height;
        if (!math::is_finite(y) || y > (double)math::FLOAT_MAX || y < -(double)math::FLOAT_MAX) return INVALID_ELEMENT~;
        node.bounds={area.x,(float)y,parent.uniform_content_width,spec.item_height}; node.layout_bounds=node.bounds;
        layout_children(state,child-1)!;
    }
}
fn void? plan_uniform(Frame frame, Node list) @private
{
    State* state=require_phase(frame,Phase.LAYOUT)!;
    NodeData* node=validate_node(frame,list)!;
    if (!node.uniform || node.uniform_planned || state.uniform_build ||
        (node.uniform_measurement.enabled && !node.uniform_measure_ready)) return WRONG_PHASE~;
    ScrollData* data=scroll_data(node.tracker)!;
    UniformListSpec spec=node.uniform_spec; UniformPlan plan;
    uint overscan=spec.overscan;
    plan.viewport=content_bounds(node);
    ScrollDelta previous=node.tracker.info()!.offset;
    plan.offset.x=clamp_scroll(previous.x,0,node.scroll_max_x);
    plan.offset.y=uniform_flip_offset(node,data,previous.y);
    node.tracker_revision=data.request != ScrollRequest.NONE ? data.revision : 0;
    switch (data.request)
    {
        case ScrollRequest.OFFSET:
        {
            plan.offset.x=clamp_scroll(data.requested.x,0,node.scroll_max_x);
            plan.offset.y=clamp_scroll(data.requested.y,0,node.scroll_max);
        }
        case ScrollRequest.TOP: plan.offset.y=0;
        case ScrollRequest.BOTTOM: plan.offset.y=node.scroll_max;
        case ScrollRequest.UNIFORM_ITEM:
        {
            if (data.index >= spec.count) { node.tracker_keep=true; break; }
            plan.offset.y=uniform_strategy_offset(spec,data.index,plan.offset.y,plan.viewport.height,node.scroll_max,data.uniform_scroll);
        }
        case ScrollRequest.INDEX:
        case ScrollRequest.ANCHOR:
        {
            if (data.index >= spec.count) { node.tracker_keep=true; break; }
            double top=(double)uniform_physical(spec,data.index)*spec.item_height;
            double requested=plan.offset.y;
            if (data.request == ScrollRequest.INDEX)
            {
                requested+=reveal_delta(top-plan.offset.y,spec.item_height,0,plan.viewport.height,data.alignment.y);
                plan.offset.x=clamp_scroll((double)plan.offset.x+reveal_delta(-(double)plan.offset.x,node.uniform_content_width,0,plan.viewport.width,data.alignment.x),0,node.scroll_max_x);
            }
            else if (data.anchor_axis == ScrollAxis.VERTICAL)
            {
                requested=top-data.requested.x;
                if (data.anchor_edge == ScrollEdge.END) requested+=(double)spec.item_height-plan.viewport.height;
            }
            else
            {
                double x=-(double)data.requested.x;
                if (data.anchor_edge == ScrollEdge.END) x+=(double)node.uniform_content_width-plan.viewport.width;
                plan.offset.x=clamp_scroll(x,0,node.scroll_max_x);
            }
            plan.offset.y=clamp_scroll(requested,0,node.scroll_max);
        }
        case ScrollRequest.KEY:
        {
            // The committed path identifies the row even if the requested new
            // viewport would omit it. Exact descendant alignment follows in prepaint.
            Slot*? resolved=resolve(frame.tree,data.target);
            if (catch resolved) { node.tracker_error=STALE_ELEMENT; break; }
            Slot* target=resolved;
            if (!path_ancestor(node.path,target.path)) { node.tracker_error=STALE_ELEMENT; break; }
            if (uniform_decoration_path(node,target.path)) break;
            Key key=target.path.keys[node.path.depth];
            if (!key || key > (Key)spec.count) { node.tracker_error=STALE_ELEMENT; break; }
            // Exact prepaint alignment of a child inside this clipped row can
            // expose one adjacent row beyond the coarse row-aligned window.
            if (target.path.depth > node.path.depth+1 && !overscan) overscan=1;
            double top=(double)uniform_physical(spec,(uint)(key-1))*spec.item_height;
            plan.offset.y=clamp_scroll((double)plan.offset.y+reveal_delta(top-plan.offset.y,spec.item_height,0,plan.viewport.height,data.alignment.y),0,node.scroll_max);
        }
        default:
    }
    uniform_range(spec,plan.offset.y,plan.viewport,&plan.first,&plan.end);
    if (plan.end > plan.first)
    {
        plan.first=plan.first > overscan ? plan.first-overscan : 0;
        ulong end=(ulong)plan.end+overscan; plan.end=end > spec.count ? spec.count : (uint)end;
    }
    if (plan.end-plan.first > LIMIT-state.node_count) return CAPACITY~;
    plan.base=(double)plan.first*spec.item_height;
    node.uniform_plan=plan; node.uniform_planned=true;
}
// A failed/early-exited callback leaves uniform_ready false. Even a caller that
// catches that failure cannot publish the incomplete materialization.
macro void? Frame.@uniform_rows(self, Node list; @body(uint index, Node row))
{
    plan_uniform(self,list)!;
    State* state=validate_frame(self)!; NodeData* node=&state.nodes[list.index];
    state.uniform_build=true; state.phase=Phase.BUILD;
    defer
    {
        state.uniform_build=false; state.uniform_wrapper=false;
        if (state.active && state.epoch == self.epoch && state.phase == Phase.BUILD) state.phase=Phase.LAYOUT;
    }
    for (uint physical=node.uniform_plan.first;physical<node.uniform_plan.end;physical++)
    {
        uint index=uniform_logical(node.uniform_spec,physical);
        state.uniform_wrapper=true;
        Node row=self.add(list,box((Key)index+1,node.uniform_spec.item_height).column(0,0).absolute().clip())!;
        state.uniform_wrapper=false; state.uniform_row=row.index;
        state.nodes[row.index].uniform_physical=physical;
        @body(index,row);
    }
    state.uniform_build=false;
    self.layout()!;
    ui::Rect area=content_bounds(node);
    if (area.x != node.uniform_plan.viewport.x || area.y != node.uniform_plan.viewport.y ||
        area.width != node.uniform_plan.viewport.width || area.height != node.uniform_plan.viewport.height) return LAYOUT_UNSTABLE~;
    node.uniform_ready=true;
}
fn void? validate_uniform_coverage(State* state) @private
{
    foreach (index,node : state.nodes[:state.node_count])
    {
        if (!node.uniform || !node_displayed(state,(uint)index)) continue;
        ui::Rect area=content_bounds(&node);
        if (area.width != node.uniform_plan.viewport.width || area.height != node.uniform_plan.viewport.height) return LAYOUT_UNSTABLE~;
        uint first; uint end;
        uniform_range(node.uniform_spec,state.candidate[node.id.slot-1].offset,node.uniform_plan.viewport,&first,&end);
        if (end > first && (first < node.uniform_plan.first || end > node.uniform_plan.end)) return LAYOUT_UNSTABLE~;
    }
}
fn UniformListInfo? ScrollHandle.uniform_info(self)
{
    ScrollData* data=scroll_geometry(self)!;
    if (!data.uniform) return INVALID_ELEMENT~;
    return data.uniform_info;
}
fn ui::Rect? uniform_child_bounds(ScrollData* data, uint index) @private
{
    UniformListSpec spec=data.uniform_info.spec;
    if (index >= spec.count) return STALE_ELEMENT~;
    double y=((double)uniform_physical(spec,index)*spec.item_height-data.snapshot.offset.y)+(double)data.viewport.y;
    if (!math::is_finite(y) || y > (double)math::FLOAT_MAX || y < -(double)math::FLOAT_MAX) return INVALID_ELEMENT~;
    double x=(double)data.viewport.x-data.snapshot.offset.x;
    if (!math::is_finite(x) || x > (double)math::FLOAT_MAX || x < -(double)math::FLOAT_MAX) return INVALID_ELEMENT~;
    return {(float)x,(float)y,data.uniform_info.content_width,spec.item_height};
}
fn uint uniform_edge_item(ScrollData* data, ScrollAxis axis, ScrollEdge edge) @private
{
    UniformListSpec spec=data.uniform_info.spec;
    if (!spec.count) return 0;
    // All rows span the same horizontal interval; physical first is the tie winner.
    if (axis == ScrollAxis.HORIZONTAL) return uniform_logical(spec,0);
    double position=data.snapshot.offset.y;
    if (edge == ScrollEdge.END) position+=data.viewport.height;
    double item=edge == ScrollEdge.START ? (position/(double)spec.item_height).floor() : (position/(double)spec.item_height).ceil()-1;
    uint physical=item <= 0 ? 0 : item >= spec.count ? spec.count-1 : (uint)item;
    return uniform_logical(spec,physical);
}
fn uint? uniform_visible_items(ScrollData* data, uint[] output) @private
{
    uint first; uint end;
    uniform_range(data.uniform_info.spec,data.snapshot.offset.y,data.viewport,&first,&end);
    if (output.len < (sz)(end-first)) return CAPACITY~;
    for (uint i=first;i<end;i++) output[i-first]=uniform_logical(data.uniform_info.spec,i);
    return end-first;
}
