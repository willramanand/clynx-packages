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
    bool aligned, anchor_end, end, pixel, nearest, retained, explicit_anchor,proportional;
    double fraction;
    double pixels;
}
fn VariableGoal? variable_goal(Frame frame, Node list) @private
{
    NodeData* node=validate_node(frame,list)!; ScrollData* scroll=scroll_data(node.tracker)!;
    ui::list::Data* data=node.variable_capture.data;
    VariableGoal result; float current=node.tracker.info()!.offset.y;
    result.anchor=variable_logical_seed(node,scroll,current,&result.retained);
    if (scroll.variable_pending.end && scroll.variable_data && scroll.variable_data.identity == data.identity &&
        scroll.variable_data.reset_revision == data.reset_revision && current == scroll.snapshot.offset.y)
    { result.anchor={data.count,0}; result.end=true; }
    if(variable_end_intent(node,scroll)){result.anchor={data.count,0};result.end=true;result.retained=false;}
    result.proportional=node.variable_behavior.proportional;result.fraction=node.variable_behavior.fraction;
    if(list_request(node,scroll)==ScrollRequest.LIST_REVEAL && node.variable_behavior.mode==ListFollowMode.TAIL && node.variable_behavior.following)return result;
    uint index=scroll.index;
    switch (list_request(node,scroll))
    {
        case ScrollRequest.TOP: result.anchor={0,0}; result.end=false; result.retained=false; return result;
        case ScrollRequest.BOTTOM: result.anchor={data.count,0}; result.end=true; result.retained=false; return result;
        case ScrollRequest.LIST_POSITION:
            result.anchor={math::min(index,data.count),index>=data.count ? 0:(double)scroll.requested.y};
            result.end=index>=data.count;result.retained=false;result.explicit_anchor=!result.end;return result;
        case ScrollRequest.LIST_REVEAL:
        {
            ui::list::Position position=resolve_list_reveal(node,scroll)!;
            result.anchor={position.index,position.offset};result.end=position.index>=data.count;
            result.retained=false;result.explicit_anchor=true;return result;
        }
        case ScrollRequest.OFFSET: result.pixel=true; result.end=false; result.retained=false; result.pixels=math::max(0.0,(double)scroll.requested.y); return result;
        case ScrollRequest.ANCHOR:
        {
            if (scroll.anchor_axis == ScrollAxis.HORIZONTAL || index >= data.count) return result;
            result.anchor={index,-(double)scroll.requested.x}; result.anchor_end=scroll.anchor_edge == ScrollEdge.END;
            result.end=false; result.retained=false; result.explicit_anchor=true;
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
    result.anchor={index,0}; result.aligned=true; result.alignment=alignment; result.end=false; result.retained=false;
    return result;
}
fn bool discovery_needs(ui::list::Data* data, uint index, bool[] sampled) @private =>
    !sampled[index] && (!data.items[index].known || !data.items[index].measured || data.items[index].size.height > 0);

// Returns the next logical row requiring a fresh sample, or count once coverage
// is ready. Unknown rows are visited by index, never replaced with invented hints.
fn uint discovery_next(NodeData* node, VariableGoal goal, bool[] sampled, bool bootstrap, double* desired) @private
{
    ui::list::Data* data=node.variable_capture.data; ui::Rect area=content_bounds(node);
    node.variable_pending={}; node.variable_hold=0;
    uint index=goal.anchor.index; double within=goal.anchor.within;
    *desired=variable_prefix(data,index)+within;
    if (area.width <= 0 || area.height <= 0)
    {
        if (bootstrap && area.width > 0)
        {
            for (uint i=index;i<data.count;i++) if (!data.items[i].known) return i;
        }
        if (goal.retained) return hold_variable(node,index,within,desired);
        if (goal.end && data.tree[1].summary.measured < data.count) node.variable_pending={false,true,data.count,0};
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
    if(goal.proportional && index<data.count && data.items[index].measured)within=item_height*goal.fraction;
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
    if (!aligned && !goal.anchor_end && !goal.pixel && !goal.explicit_anchor && index < data.count && sampled[index] && data.items[index].measured)
    { within=math::min(within,(double)data.items[index].size.height); }
    double preserved=within; bool provisional=false;
    uint first=index; uint end=index; double after=0; double before=0;
    double trailing=(double)area.height+node.variable_options.overdraw;
    while (end < data.count && after-within < trailing)
    {
        if (discovery_needs(data,end,sampled)) return end;
        provisional|=variable_unready(node,end);
        after+=data.items[end++].size.height;
    }
    if (provisional && index < data.count) return hold_variable(node,index,preserved,desired);
    if (end == data.count && after-within < area.height) within=after-(double)area.height;
    while (first && before < (double)node.variable_options.overdraw-within)
    {
        if (discovery_needs(data,first-1,sampled)) return first-1;
        provisional|=variable_unready(node,first-1);
        if (provisional && index < data.count) return hold_variable(node,index,preserved,desired);
        before+=data.items[--first].size.height;
    }
    if (!first && within < -before && node.variable_options.alignment!=ListAlignment.BOTTOM)
    {
        within=-before;
        while (end < data.count && after-within < trailing)
        {
            if (discovery_needs(data,end,sampled)) return end;
            provisional|=variable_unready(node,end);
            after+=data.items[end++].size.height;
        }
    }
    if (provisional)
    {
        if (index < data.count) return hold_variable(node,index,preserved,desired);
        node.variable_pending={false,true,data.count,0};
        *desired=variable_prefix(data,index)+within;
        return data.count;
    }
    // Ordinary discovery admits a real positive frontier. Exact keyed reveal
    // additionally covers a viewport of neighbors around potentially tall rows.
    double extra=0; bool keyed=scroll_data(node.tracker)!!.request == ScrollRequest.KEY;
    for (uint i=end;i<data.count;i++)
    {
        if (!data.items[i].known) return i;
        if (keyed && discovery_needs(data,i,sampled)) return i;
        extra+=data.items[i].size.height;
        if (extra >= (keyed ? (double)area.height : 0.0) && data.items[i].size.height > 0) break;
    }
    extra=0;
    for (uint i=first;i>0;i--)
    {
        if (!data.items[i-1].known) return i-1;
        if (keyed && discovery_needs(data,i-1,sampled)) return i-1;
        extra+=data.items[i-1].size.height;
        if (extra >= (keyed ? (double)area.height : 0.0) && data.items[i-1].size.height > 0) break;
    }
    *desired=variable_prefix(data,index)+within;
    return data.count;
}
fn void finish_discovery(Frame frame, Node list, double desired) @private
{
    NodeData* node=&frame.tree.state.nodes[list.index]; ui::list::Data* data=node.variable_capture.data;
    node.variable_hold=desired;
    node.scroll_max=variable_limit(node,data.tree[1].summary.height,node.variable_plan.viewport.height);
    node.variable_plan.offset.y=clamp_scroll(desired,0,node.scroll_max);
    double start=math::max(0.0,(double)node.variable_plan.offset.y-node.variable_options.overdraw);
    double height=(double)node.variable_plan.viewport.height+node.variable_options.overdraw+(double)node.variable_plan.offset.y-start;
    node.variable_plan.first=0; node.variable_plan.end=0;
    if (node.variable_plan.viewport.width > 0 && node.variable_plan.viewport.height > 0)
    { variable_range(data,start,height,&node.variable_plan.first,&node.variable_plan.end); }
    if (scroll_data(node.tracker)!!.request == ScrollRequest.KEY && node.variable_plan.end > node.variable_plan.first &&
        !node.variable_pending.anchor && !node.variable_pending.end)
    {
        expand_variable_key(node,scroll_data(node.tracker)!!,&node.variable_plan);
    }
    node.variable_plan.base=variable_prefix(data,node.variable_plan.first);
    if (data.tree[1].summary.unknown && (node.variable_plan.viewport.height <= 0 || node.variable_plan.viewport.width <= 0)) node.tracker_keep=true;
    ScrollData* scroll=scroll_data(node.tracker)!!;
    if ((node.variable_pending.anchor || node.variable_pending.end) && !node.tracker_error &&
        !(scroll.request == ScrollRequest.ANCHOR && scroll.anchor_axis == ScrollAxis.HORIZONTAL)) node.tracker_keep=true;
}
