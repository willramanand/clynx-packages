// Original C3 adaptation of GPUI's logical forward/backward list measurement.
// Zed f0d896f2c18a543335eb155f729d36b624695591, elements/list.rs,
// blob 070d4b081eadd13fde1726792b01d557f1964653. No Rust source copied.
module ui::elements;
import ui, ui::list @public, std::math;

struct VariableGoal @private
{
    VariableAnchor anchor;
    VariableAnchor fallback;
    RevealAlign alignment;
    bool aligned, anchor_end, end, pixel, nearest;
    double pixels;
}
fn VariableGoal? variable_goal(Frame frame, Node list) @private
{
    NodeData* node=validate_node(frame,list)!; ScrollData* scroll=scroll_data(node.tracker)!;
    ui::list::Data* data=node.variable_capture.data;
    VariableGoal result={.anchor=variable_logical_seed(node,scroll,node.tracker.info()!.offset.y)};
    uint index=scroll.index;
    switch (scroll.request)
    {
        case ScrollRequest.TOP: result.anchor={0,0}; return result;
        case ScrollRequest.BOTTOM: result.anchor={data.count,0}; result.end=true; return result;
        case ScrollRequest.OFFSET: result.pixel=true; result.pixels=math::max(0.0,(double)scroll.requested.y); return result;
        case ScrollRequest.ANCHOR:
        {
            if (scroll.anchor_axis == ScrollAxis.HORIZONTAL || index >= data.count) return result;
            result.anchor={index,-(double)scroll.requested.x}; result.anchor_end=scroll.anchor_edge == ScrollEdge.END;
            return result;
        }
        case ScrollRequest.KEY:
        {
            Slot*? target=resolve(frame.tree,scroll.target); if (catch target) return result;
            Path path=((Slot*)target).path;
            if (!path_ancestor(node.path,path) || path.depth < node.path.depth+2 || path.keys[node.path.depth] != (Key)data.identity) return result;
            index=variable_find(data,(ulong)path.keys[node.path.depth+1]);
        }
        case ScrollRequest.INDEX: break;
        default: return result;
    }
    if (index >= data.count) return result;
    RevealAlign alignment=scroll.alignment.y;
    result.fallback=result.anchor;
    if (alignment == RevealAlign.NEAREST)
    {
        result.nearest=true;
        alignment=index <= result.anchor.index ? RevealAlign.START : RevealAlign.END;
    }
    result.anchor={index,0}; result.aligned=true; result.alignment=alignment;
    return result;
}
fn bool discovery_needs(ui::list::Data* data, uint index, bool[] sampled) @private =>
    !sampled[index] && (!data.items[index].known || !data.items[index].measured || data.items[index].size.height > 0);

// Returns the next logical row requiring a fresh sample, or count once coverage
// is ready. Unknown rows are visited by index, never replaced with invented hints.
fn uint discovery_next(NodeData* node, VariableGoal goal, bool[] sampled, bool bootstrap, double* desired) @private
{
    ui::list::Data* data=node.variable_capture.data; ui::Rect area=content_bounds(node);
    uint index=goal.anchor.index; double within=goal.anchor.within;
    *desired=variable_prefix(data,index)+within;
    if (area.width <= 0 || area.height <= 0)
    {
        if (bootstrap && area.width > 0)
        {
            for (uint i=index;i<data.count;i++) if (!data.items[i].known) return i;
        }
        return data.count;
    }
    if (goal.pixel)
    {
        double prefix=0; double required=goal.pixels+(double)area.height+node.variable_options.overdraw;
        for (uint i=0;i<data.count && prefix <= required;i++)
        {
            if (discovery_needs(data,i,sampled)) return i;
            prefix+=data.items[i].size.height;
        }
        index=variable_at(data,goal.pixels);
        within=index == data.count ? 0 : goal.pixels-variable_prefix(data,index);
    }
    if (index < data.count && (goal.aligned || goal.anchor_end) && discovery_needs(data,index,sampled)) return index;
    double item_height=index < data.count ? data.items[index].size.height : 0;
    bool aligned=goal.aligned;
    if (goal.nearest)
    {
        double current=variable_prefix(data,goal.fallback.index)+goal.fallback.within;
        double top=variable_prefix(data,index);
        uint low=math::min(index,goal.fallback.index); uint high=math::max(index+1,goal.fallback.index);
        if (!ui::list::range_entry(data,low,high).summary.unknown && top >= current && top+item_height <= current+area.height)
        { index=goal.fallback.index; within=goal.fallback.within; aligned=false; }
        else if (item_height > area.height) goal.alignment=RevealAlign.START;
    }
    if (aligned)
    {
        within=0;
        if (goal.alignment == RevealAlign.CENTER) within=(item_height-(double)area.height)/2;
        if (goal.alignment == RevealAlign.END) within=item_height-(double)area.height;
    }
    if (goal.anchor_end) within+=item_height-(double)area.height;
    uint first=index; uint end=index; double after=0; double before=0;
    double trailing=(double)area.height+node.variable_options.overdraw;
    while (end < data.count && after-within < trailing)
    {
        if (discovery_needs(data,end,sampled)) return end;
        after+=data.items[end++].size.height;
    }
    if (end == data.count && after-within < area.height) within=after-(double)area.height;
    while (first && before < (double)node.variable_options.overdraw-within)
    {
        if (discovery_needs(data,first-1,sampled)) return first-1;
        before+=data.items[--first].size.height;
    }
    if (!first && within < -before)
    {
        within=-before;
        while (end < data.count && after-within < trailing)
        {
            if (discovery_needs(data,end,sampled)) return end;
            after+=data.items[end++].size.height;
        }
    }
    // One additional positive row on each frontier admits real pixel motion at
    // an exactly filled known viewport without assigning sizes to unknown rows.
    for (uint i=end;i<data.count;i++)
    {
        if (!data.items[i].known) return i;
        if (data.items[i].size.height > 0 && scroll_data(node.tracker)!!.request == ScrollRequest.KEY && !sampled[i]) return i;
        if (data.items[i].size.height > 0) break;
    }
    for (uint i=first;i>0;i--)
    {
        if (!data.items[i-1].known) return i-1;
        if (data.items[i-1].size.height > 0 && scroll_data(node.tracker)!!.request == ScrollRequest.KEY && !sampled[i-1]) return i-1;
        if (data.items[i-1].size.height > 0) break;
    }
    *desired=variable_prefix(data,index)+within;
    return data.count;
}
fn void finish_discovery(Frame frame, Node list, double desired) @private
{
    NodeData* node=&frame.tree.state.nodes[list.index]; ui::list::Data* data=node.variable_capture.data;
    node.variable_plan.offset.y=clamp_scroll(desired,0,node.scroll_max);
    double start=math::max(0.0,(double)node.variable_plan.offset.y-node.variable_options.overdraw);
    double height=(double)node.variable_plan.viewport.height+node.variable_options.overdraw+(double)node.variable_plan.offset.y-start;
    node.variable_plan.first=0; node.variable_plan.end=0;
    if (node.variable_plan.viewport.width > 0 && node.variable_plan.viewport.height > 0)
    { variable_range(data,start,height,&node.variable_plan.first,&node.variable_plan.end); }
    if (scroll_data(node.tracker)!!.request == ScrollRequest.KEY && node.variable_plan.end > node.variable_plan.first)
    {
        while (node.variable_plan.first && !data.items[--node.variable_plan.first].size.height) {}
        while (node.variable_plan.end < data.count) { if (data.items[node.variable_plan.end++].size.height) break; }
    }
    node.variable_plan.base=variable_prefix(data,node.variable_plan.first);
    if (data.tree[1].summary.unknown && (node.variable_plan.viewport.height <= 0 || node.variable_plan.viewport.width <= 0)) node.tracker_keep=true;
}
