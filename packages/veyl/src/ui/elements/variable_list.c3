// Original C3 adaptation of GPUI variable list virtualization and anchoring.
// Zed f0d896f2c18a543335eb155f729d36b624695591, elements/list.rs,
// blob 070d4b081eadd13fde1726792b01d557f1964653. No Rust source copied.
module ui::elements;
import ui, gpui, ui::list @public, std::math;

enum ListMeasuring { VISIBLE, ALL }
struct VariableListOptions { float overdraw; ListWidth horizontal; float content_width; ListSizing sizing; ListMeasuring measuring; ListAlignment alignment; }
struct VariablePending { bool anchor, end; uint index; double offset; }
struct VariableListInfo { uint count, first, end; float content_width; ulong revision; uint unknown; double known_height; bool provisional; VariablePending pending; }
struct VariableAnchor @private { uint index; double within; }
fn double virtual_base(NodeData* node) @private => node.uniform ? node.uniform_plan.base : node.variable ? node.variable_plan.base : 0;
fn double variable_prefix(ui::list::Data* data, uint index) @private => ui::list::range_entry(data,0,index).summary.height;
fn uint variable_at(ui::list::Data* data, double offset) @private
{
    if (offset >= data.tree[1].summary.height) return data.count;
    uint node=1;
    while (node < ui::list::ITEM_LIMIT)
    {
        double height=data.tree[node*2].summary.height;
        if (offset < height) { node*=2; }
        else { offset-=height; node=node*2+1; }
    }
    return node-ui::list::ITEM_LIMIT;
}
fn void variable_range(ui::list::Data* data, double offset, double height, uint* first, uint* end) @private
{
    *first=0; *end=0; if (height <= 0) return;
    *first=variable_at(data,offset); *end=variable_at(data,offset+height);
    if (*end < data.count && variable_prefix(data,*end) < offset+height) (*end)++;
}
fn uint variable_find(ui::list::Data* data, ulong id) @private
{
    for (uint i=0;i<data.count;i++) if (data.items[i].id.value == id) return i;
    return data.count;
}
fn float variable_row_width(NodeData* node, ui::Rect area) @private
{
    if (node.variable_options.horizontal == ListWidth.FIT_LIST) return area.width;
    return math::max(area.width,math::max(node.variable_options.content_width,node.variable_capture.data.tree[1].summary.width));
}
fn Node? Frame.variable_list(self, Node parent, Element description, ui::list::State model, ScrollHandle handle, VariableListOptions options={})
{
    State* state=require_phase(self,Phase.BUILD)!;
    refuse_in_tooltip(state)!;
    if (state.measurement || !math::is_finite(options.overdraw) || options.overdraw < 0 ||
        options.measuring < ListMeasuring.VISIBLE || options.measuring > ListMeasuring.ALL || (uint)options.alignment>1 ||
        !valid_uniform_options({options.horizontal,options.content_width,options.sizing}) ||
        description.text.len || description.has_image || description.has_tracker || description.editable) return INVALID_ELEMENT~;
    ui::list::Capture* capture=ui::list::capture(model,self.tree.app)!;
    defer catch ui::list::drop_capture(&capture);
    description=description.column(description.padding,0).no_wrap().scroll_y().track_scroll(handle);
    description.scrolls_x=options.horizontal == ListWidth.UNCONSTRAINED;
    Node result=self.add(parent,description)!;
    NodeData* node=&state.nodes[result.index];
    node.variable=true;node.variable_options=options;node.variable_capture=capture;capture=null;
    node.variable_behavior=scroll_data(handle)!.variable_behavior;
    node.variable_behavior.extra_focus=false;
    node.variable_behavior.focused_index=variable_focused_index(self.tree,node.variable_capture.data);
    bool previous=state.uniform_wrapper; state.uniform_wrapper=true; defer state.uniform_wrapper=previous;
    // A model identity namespace prevents equal local row IDs in another model
    // from reusing the old list's element authority at the same description key.
    Node group=self.add(result,box((Key)node.variable_capture.data.identity,0).column(0,0))!;
    state.nodes[group.index].variable_group=true; node.variable_group_index=group.index+1;
    return result;
}
fn void? layout_variable(State* state, uint index, ui::Rect area) @private
{
    NodeData* parent=&state.nodes[index]; ui::list::Data* data=parent.variable_capture.data;
    double height=data.tree[1].summary.height;
    if (height > (double)math::FLOAT_MAX) return INVALID_ELEMENT~;
    double step=(double)((float)height).nexthigher()-(double)(float)height;
    for (uint i=0;i<data.count;i++)
    {
        if (data.items[i].size.height > 0 && step > data.items[i].size.height) return INVALID_ELEMENT~;
    }
    parent.scroll_min=0; parent.scroll_max=variable_limit(parent,height,area.height);
    parent.variable_behavior.bottom_shift=parent.variable_options.alignment==ListAlignment.BOTTOM && height<area.height ? (float)((double)area.height-height):0;
    parent.variable_width=variable_row_width(parent,area);
    parent.scroll_min_x=0; parent.scroll_max_x=uniform_max((double)parent.variable_width-area.width);
    if ((area.height > 0 && (double)parent.scroll_max.nexthigher()-(double)parent.scroll_max > area.height) ||
        (area.width > 0 && (double)parent.scroll_max_x.nexthigher()-(double)parent.scroll_max_x > area.width)) return INVALID_ELEMENT~;
    if (!parent.variable_group_index) return;
    NodeData* group=&state.nodes[parent.variable_group_index-1]; group.bounds=area; group.layout_bounds=area;
    for (uint child=group.first_child;child;child=state.nodes[child-1].next_sibling)
    {
        NodeData* row=&state.nodes[child-1];
        double y=(variable_prefix(data,row.variable_index)-parent.variable_plan.base)+(double)area.y+parent.variable_behavior.bottom_shift;
        if(parent.variable_behavior.extra_focus && row.variable_index==parent.variable_behavior.focused_index)y=(double)area.y+area.height+parent.variable_plan.offset.y-parent.variable_plan.base+data.items[row.variable_index].size.height+1;
        if (!math::is_finite(y) || y > (double)math::FLOAT_MAX || y < -(double)math::FLOAT_MAX) return INVALID_ELEMENT~;
        row.bounds={area.x,(float)y,parent.variable_width,data.items[row.variable_index].size.height}; row.layout_bounds=row.bounds;
        layout_children(state,child-1)!;
    }
}
fn VariableAnchor variable_logical_seed(NodeData* node, ScrollData* scroll, float current, bool* retained=null) @private
{
    if (retained) *retained=false;
    ui::list::Data* fresh=node.variable_capture.data; ui::list::Data* old=scroll.variable_data;
    if (!old || old.identity != fresh.identity)
    {
        if (fresh.tree[1].summary.unknown) return {0,0};
        uint index=variable_at(fresh,current);
        return {index,index == fresh.count ? 0 : (double)current-variable_prefix(fresh,index)};
    }
    if (old.reset_revision != fresh.reset_revision) return {0,0};
    bool held=scroll.variable_pending.anchor && current == scroll.snapshot.offset.y;
    ui::list::Position source_anchor;
    bool authored=!held && retained_list_anchor(scroll,old,&source_anchor);
    uint anchor=held ? scroll.variable_pending.index : authored ? source_anchor.index:variable_at(old,current);
    if (anchor == old.count) return authored ? (VariableAnchor){fresh.count,source_anchor.offset}:(VariableAnchor){0,0};
    double within=held ? scroll.variable_pending.offset : authored ? source_anchor.offset:(double)current-variable_prefix(old,anchor);
    double original_within=within;
    uint index=variable_find(fresh,old.items[anchor].id.value);
    if (index == fresh.count)
    {
        within=0; index=0;
        for (uint i=anchor;i>0;i--)
        {
            uint predecessor=variable_find(fresh,old.items[i-1].id.value);
            if (predecessor < fresh.count) { index=predecessor+1; break; }
        }
    }
    else
    {
        if (held)
        {
            if (retained) *retained=true;
            if (fresh.items[index].measured) within=math::min(within,(double)fresh.items[index].size.height);
        }
        else { within=math::min(within,(double)fresh.items[index].size.height); }
    }
    variable_remeasurement(node,scroll,anchor,index,original_within);
    within=variable_anchor_within(node,index,within);
    return {index,within};
}
fn float variable_seed(NodeData* node, ScrollData* scroll, float current) @private
{
    VariableAnchor anchor=variable_logical_seed(node,scroll,current);
    return clamp_scroll(variable_prefix(node.variable_capture.data,anchor.index)+anchor.within,0,node.scroll_max);
}
fn void? plan_variable(Frame frame, Node list) @private
{
    State* state=require_phase(frame,Phase.LAYOUT)!; NodeData* node=validate_node(frame,list)!;
    if (!node.variable || state.uniform_build) return WRONG_PHASE~;
    ui::list::Data* model=node.variable_capture.data;
    ScrollData* scroll=scroll_data(node.tracker)!;
    UniformPlan plan; plan.viewport=content_bounds(node);
    ScrollDelta previous=node.tracker.info()!.offset;
    plan.offset={clamp_scroll(previous.x,0,node.scroll_max_x),variable_seed(node,scroll,previous.y)};
    node.tracker_revision=scroll.request != ScrollRequest.NONE ? scroll.revision : 0;
    node.tracker_keep=false; fault cleared; node.tracker_error=cleared;
    uint index=scroll.index; bool target_row=false;
    switch (list_request(node,scroll))
    {
        case ScrollRequest.OFFSET: plan.offset={clamp_scroll(scroll.requested.x,0,node.scroll_max_x),clamp_scroll(scroll.requested.y,0,node.scroll_max)};
        case ScrollRequest.TOP: plan.offset.y=0;
        case ScrollRequest.BOTTOM: plan.offset.y=node.scroll_max;
        case ScrollRequest.LIST_POSITION:
            plan.offset.y=index>=model.count ? node.scroll_max:clamp_scroll(variable_prefix(model,index)+(double)scroll.requested.y,0,node.scroll_max);
        case ScrollRequest.LIST_REVEAL:
        {
            ui::list::Position position=resolve_list_reveal(node,scroll)!;
            plan.offset.y=clamp_scroll(variable_prefix(model,position.index)+position.offset,0,node.scroll_max);
        }
        case ScrollRequest.UNIFORM_ITEM: node.tracker_error=NOT_UNIFORM_LIST;
        case ScrollRequest.INDEX:
        case ScrollRequest.ANCHOR: target_row=true;
        case ScrollRequest.KEY:
        {
            Slot*? resolved=resolve(frame.tree,scroll.target);
            if (catch resolved) { node.tracker_error=STALE_ELEMENT; break; }
            Slot* target=resolved;
            if (!path_ancestor(node.path,target.path) || target.path.depth < node.path.depth+2 ||
                target.path.keys[node.path.depth] != (Key)model.identity) { node.tracker_error=STALE_ELEMENT; break; }
            index=variable_find(model,(ulong)target.path.keys[node.path.depth+1]); target_row=true;
            if (index == model.count) { node.tracker_error=STALE_ELEMENT; target_row=false; }
        }
        default:
    }
    if (target_row)
    {
        if (index >= model.count) { node.tracker_keep=true; }
        else
        {
            double top=variable_prefix(model,index); double height=model.items[index].size.height;
            if (scroll.request == ScrollRequest.ANCHOR)
            {
                if (scroll.anchor_axis == ScrollAxis.VERTICAL)
                {
                    double value=top-scroll.requested.x;
                    if (scroll.anchor_edge == ScrollEdge.END) value+=height-plan.viewport.height;
                    plan.offset.y=clamp_scroll(value,0,node.scroll_max);
                }
                else
                {
                    double value=-(double)scroll.requested.x;
                    if (scroll.anchor_edge == ScrollEdge.END) value+=(double)node.variable_width-plan.viewport.width;
                    plan.offset.x=clamp_scroll(value,0,node.scroll_max_x);
                }
            }
            else
            {
                plan.offset.y=clamp_scroll((double)plan.offset.y+reveal_delta(top-plan.offset.y,height,0,plan.viewport.height,scroll.alignment.y),0,node.scroll_max);
                plan.offset.x=clamp_scroll((double)plan.offset.x+reveal_delta(-(double)plan.offset.x,node.variable_width,0,plan.viewport.width,scroll.alignment.x),0,node.scroll_max_x);
            }
        }
    }
    if(variable_end_intent(node,scroll))plan.offset.y=node.scroll_max;
    double start=math::max(0.0,(double)plan.offset.y-node.variable_options.overdraw);
    double height=(double)plan.viewport.height+node.variable_options.overdraw+(double)plan.offset.y-start;
    if (plan.viewport.width > 0 && plan.viewport.height > 0) variable_range(model,start,height,&plan.first,&plan.end);
    if (scroll.request == ScrollRequest.KEY && plan.end > plan.first)
    {
        expand_variable_key(node,scroll,&plan);
    }
    plan.base=variable_prefix(model,plan.first); node.variable_plan=plan; node.variable_planned=true;
}
macro void? @build_variable_rows(Frame self, Node list; @body(uint index, Node row)) @private
{
    State* state=validate_frame(self)!; NodeData* node=&state.nodes[list.index]; ui::list::Data* data=node.variable_capture.data;
    uint extra=variable_extra_focus(node);
    uint rows=extra<data.count ? 1:0;
    for (uint i=node.variable_plan.first;i<node.variable_plan.end;i++) if (data.items[i].size.height > 0) rows++;
    if (rows > LIMIT-state.node_count) return CAPACITY~;
    state.uniform_build=true; state.phase=Phase.BUILD;
    defer
    {
        state.uniform_build=false; state.uniform_wrapper=false;
        if (state.active && state.epoch == self.epoch && state.phase == Phase.BUILD) state.phase=Phase.LAYOUT;
    }
    uint normal=node.variable_plan.end-node.variable_plan.first;
    for(uint ordinal=0;ordinal<normal+(extra<data.count ? 1:0);ordinal++)
    {
        uint index=ordinal<normal ? node.variable_plan.first+ordinal:extra;
        ui::list::Item item=data.items[index];if(!item.size.height && ordinal<normal)continue;
        state.uniform_wrapper=true;
        Node row=self.add({self,node.variable_group_index-1},box((Key)item.id.value,item.size.height).column(0,0).absolute().clip())!;
        state.uniform_wrapper=false; state.uniform_row=row.index; state.nodes[row.index].variable_index=index;
        state.nodes[row.index].variable_row=true; state.nodes[row.index].variable_row_owner=list.index+1;
        state.nodes[row.index].variable_ready_value=true;
        @body(index,row);
        if (state.nodes[row.index].variable_ready_declared && state.nodes[row.index].variable_ready_value != data.items[index].measured) return LAYOUT_UNSTABLE~;
    }
    state.uniform_build=false; self.layout()!;
    ui::Rect area=content_bounds(node); ui::Rect planned=node.variable_plan.viewport;
    if (area.x != planned.x || area.y != planned.y || area.width != planned.width || area.height != planned.height) return LAYOUT_UNSTABLE~;
    node.variable_snapshot=mem::new(ui::list::Data); *node.variable_snapshot=*data;
    node.variable_ready=true;
}
macro void? Frame.@variable_rows(self, Node list; @body(uint index, Node row))
{
    NodeData* node=validate_node(self,list)!;
    if (!node.variable || node.variable_started) return WRONG_PHASE~;
    if (node.variable_capture.data.tree[1].summary.unknown) return ui::list::UNKNOWN_HEIGHT~;
    node.variable_started=true; prepare_cached_pending(self,list)!; plan_variable(self,list)!;
    if (node.variable_pending.anchor || node.variable_pending.end) finish_discovery(self,list,node.variable_hold);
    @build_variable_rows(self,list; uint index, Node row) { @body(index,row); }!;
}
fn void? validate_variable_coverage(State* state) @private
{
    foreach (index,node : state.nodes[:state.node_count])
    {
        if (!node.variable || !node_displayed(state,(uint)index)) continue;
        ui::Rect area=content_bounds(&node); uint first; uint end;
        if (area.width != node.variable_plan.viewport.width || area.height != node.variable_plan.viewport.height) return LAYOUT_UNSTABLE~;
        variable_range(node.variable_capture.data,state.candidate[node.id.slot-1].offset,area.height,&first,&end);
        if (area.width > 0 && end > first && (first < node.variable_plan.first || end > node.variable_plan.end)) return LAYOUT_UNSTABLE~;
    }
}
