// Original explicit-lease adaptation of pinned GPUI ScrollHandle requests.
module ui::elements;
import gpui @public, ui, ownership, ownership::lease @public, std::math;
import ui::list @public;
excuse { SCROLL_REGISTRY_CLOSED, SCROLL_ALREADY_TRACKED, SCROLL_NOT_BOUND, NOT_SCROLL_DESCENDANT }
enum RevealAlign { NEAREST, START, CENTER, END }
struct RevealOptions { RevealAlign x, y; }
struct ScrollSnapshot
{
    ScrollDelta offset, minimum, maximum;
    uint children;
    bool horizontal, vertical, bound, pending;
    bool estimated;
    fault error;
}
enum ScrollRequest @private { NONE, OFFSET, TOP, BOTTOM, INDEX, KEY, ANCHOR, UNIFORM_ITEM, LIST_POSITION, LIST_REVEAL }
struct ScrollChild @private { ElementId id; ui::Rect bounds; }
struct ScrollData @private
{
    Tree* bound_tree;
    ElementId binding;
    Tree* staging_tree;
    ulong staging_epoch, revision;
    ScrollRequest request;
    ScrollDelta requested;
    RevealOptions alignment;
    UniformScrollOptions uniform_scroll;
    ScrollAxis anchor_axis;
    ScrollEdge anchor_edge;
    uint index;
    ElementId target;
    ScrollSnapshot snapshot;
    ui::Rect viewport;
    bool geometry_stale;
    bool variable;
    ui::list::Data* variable_data;
    ui::list::Weak variable_model;
    ui::Rect list_bounds;float list_padding;ui::layout::BoxEdges list_insets;
    bool list_dragging,list_callback_busy;
    double list_drag_height;ulong list_drag_reset,list_drag_identity;
    ListAlignment list_alignment;
    bool list_source_request;ulong list_request_identity,list_request_reset;
    bool list_reveal_resolved,list_reveal_anchor_known;
    ui::list::Position list_reveal_anchor;
    VariableListInfo variable_info;
    VariablePending variable_pending;
    VariableBehavior variable_behavior;
    ulong variable_pending_revision;
    bool uniform;
    bool uniform_history, last_uniform_flipped;
    double last_uniform_height;
    float last_uniform_viewport;
    UniformListInfo uniform_info;
    ScrollChild[] children; // heap; sized by reserve_scroll_children before commit
}
struct ScrollResource @private { ScrollData* data; }
fn void ScrollResource.dispose(&self) { mem::free(self.data.variable_data); mem::free(self.data.children.ptr); mem::free(self.data); *self={}; }
alias ScrollLeases = lease::Registry{ScrollResource};
alias ScrollOwner = lease::Owner{ScrollResource};
alias ScrollWeak = lease::Weak{ScrollResource};
struct ScrollRegistry { ScrollRegistry* anchor; gpui::App* app; ulong app_identity; ScrollLeases leases; bool closed; }
struct ScrollHandle { ScrollRegistry* registry; ScrollOwner token; }
struct WeakScrollHandle { ScrollRegistry* registry; ScrollWeak token; }
struct TrackedScroll @private { ScrollHandle owner; ElementId id; }
fn void? scroll_registry_ok(ScrollRegistry* registry) @private
{
    if (!registry || !registry.anchor || registry.closed) return SCROLL_REGISTRY_CLOSED~;
    if (registry.anchor != registry) return ownership::REGISTRY_MOVED~;
    gpui::validate_app(registry.app)!;
    if (registry.app.identity != registry.app_identity) return gpui::WRONG_APP~;
}
fn ScrollData*? scroll_data(ScrollHandle handle) @private
{
    if (!handle.registry) return ownership::STALE_HANDLE~;
    scroll_registry_ok(handle.registry)!;
    if (handle.token.registry != &handle.registry.leases) return ownership::STALE_HANDLE~;
    return lease::access{ScrollResource}(handle.token)!.data;
}
fn void? ScrollRegistry.init(&self, gpui::App* app)
{
    if (self.anchor) return gpui::ALREADY_INITIALIZED~;
    gpui::attach_resource(app)!;
    self.anchor=self; self.app=app; self.app_identity=app.identity;
}
fn void? ScrollRegistry.close(&self)
{
    scroll_registry_ok(self)!; self.leases.close()!;
    self.closed=true; gpui::detach_resource(self.app);
}
fn ScrollHandle? ScrollRegistry.create(&self)
{
    scroll_registry_ok(self)!;
    ScrollResource source={mem::new(ScrollData)}; defer catch source.dispose();
    return {self,self.leases.new(source)!};
}
fn void ScrollRegistry.dispose(&self){if(self.anchor && !self.closed)self.close()!!;}
fn ScrollHandle? ScrollHandle.clone(self) { (void)scroll_data(self)!; return {self.registry,self.token.clone()!}; }
fn ScrollHandle ScrollHandle.take(&self) { ScrollHandle result=*self; *self={}; return result; }
fn void? ScrollHandle.release(&self) { (void)scroll_data(*self)!; self.token.release()!; *self={}; }
fn void ScrollHandle.dispose(&self){if(self.registry)self.release()!!;}
fn WeakScrollHandle? ScrollHandle.downgrade(self) { (void)scroll_data(self)!; return {self.registry,self.token.downgrade()!}; }
fn ScrollHandle? WeakScrollHandle.upgrade(self)
{
    if (!self.registry) return ownership::STALE_HANDLE~;
    scroll_registry_ok(self.registry)!;
    if (self.token.registry != &self.registry.leases) return ownership::STALE_HANDLE~;
    return {self.registry,self.token.upgrade()!};
}
fn Element Element.track_scroll(self, ScrollHandle handle) { self.tracker=handle; self.has_tracker=true; return self; }
fn ScrollSnapshot? ScrollHandle.info(self)
{
    ScrollData* data=scroll_data(self)!; ScrollSnapshot result=data.snapshot;
    result.bound=data.bound_tree != null; result.pending=data.request != ScrollRequest.NONE;
    if (data.bound_tree)
    {
        Slot* slot=resolve(data.bound_tree,data.binding)!;
        result.offset={slot.offset_x,slot.offset};
        result.minimum={slot.scroll_min_x,slot.scroll_min}; result.maximum={slot.scroll_max_x,slot.scroll_max};
    }
    return result;
}
fn ScrollDelta? ScrollHandle.offset(self) => self.info()!.offset;
fn ui::Rect? ScrollHandle.bounds(self)
{
    ScrollData* data=scroll_geometry(self)!;
    return data.viewport;
}
fn uint? ScrollHandle.children_count(self) => scroll_data(self)!.snapshot.children;
fn ui::Rect? ScrollHandle.child_bounds(self, uint index)
{
    ScrollData* data=scroll_geometry(self)!;
    if (index >= data.snapshot.children) return STALE_ELEMENT~;
    if (data.uniform) return uniform_child_bounds(data,index);
    if (data.variable) return variable_child_bounds(data,index);
    return data.children[index].bounds;
}
fn bool valid_reveal(RevealOptions value) @private => value.x >= RevealAlign.NEAREST && value.x <= RevealAlign.END && value.y >= RevealAlign.NEAREST && value.y <= RevealAlign.END;
fn void? request_room(ScrollData* data) @private
{
    if(data.list_callback_busy)return ui::list::callbacks::HANDLER_BUSY~;
    if (data.staging_tree || (data.bound_tree && validate_tree(data.bound_tree)!.active)) return FRAME_BUSY~;
    if (data.revision == ulong::max) return GENERATION_EXHAUSTED~;
}
fn void? queue_scroll(ScrollHandle handle, ScrollRequest kind, ScrollDelta value={}, uint index=0, ElementId target={}, RevealOptions alignment={}) @private
{
    ScrollData* data=scroll_data(handle)!; request_room(data)!;
    if (!math::is_finite(value.x) || !math::is_finite(value.y) || !valid_reveal(alignment)) return INVALID_ELEMENT~;
    variable_explicit_scroll(data,kind);
    data.revision++; data.request=kind; data.requested=value; data.index=index; data.target=target; data.alignment=alignment;
    data.list_source_request=false;
    data.list_reveal_resolved=false;data.list_reveal_anchor_known=false;
    fault cleared; data.snapshot.error=cleared; handle.registry.app.invalidate()!;
}
fn void? ScrollHandle.set_offset(self, ScrollDelta value) { queue_scroll(self,ScrollRequest.OFFSET,value)!; }
fn void? ScrollHandle.scroll_to_top(self) { queue_scroll(self,ScrollRequest.TOP)!; }
fn void? ScrollHandle.scroll_to_bottom(self) { queue_scroll(self,ScrollRequest.BOTTOM)!; }
fn void? ScrollHandle.reveal_item(self, uint index, RevealOptions alignment={}) { queue_scroll(self,ScrollRequest.INDEX,{},index,{},alignment)!; }
fn void? ScrollHandle.scroll_to_item(self, uint index) { self.reveal_item(index)!; }
fn void? ScrollHandle.scroll_to_top_of_item(self, uint index) { self.reveal_item(index,{.y=RevealAlign.START})!; }
fn bool path_ancestor(Path* ancestor, Path* child) @private
{
    if (!ancestor.depth || ancestor.depth >= child.depth) return false;
    for (uint i=0;i<ancestor.depth;i++) if (!path_segment_equal(ancestor,child,i)) return false;
    return true;
}
fn void? ScrollHandle.reveal(self, ElementId target, RevealOptions alignment={})
{
    ScrollData* data=scroll_data(self)!;
    if (!data.bound_tree) return SCROLL_NOT_BOUND~;
    (void)resolve(data.bound_tree,target)!; (void)resolve(data.bound_tree,data.binding)!;
    if (!path_ancestor(resolve_path(data.bound_tree,data.binding)!,resolve_path(data.bound_tree,target)!)) return NOT_SCROLL_DESCENDANT~;
    queue_scroll(self,ScrollRequest.KEY,{},0,target,alignment)!;
}
fn uint? Tree.reveal(&self, ElementId target, RevealOptions alignment={})
{
    State* state=validate_tree(self)!;
    if (state.active) return FRAME_BUSY~;
    if (!valid_reveal(alignment)) return INVALID_ELEMENT~;
    Path* child=resolve_path(self,target)!;
    if (state.tracked_count > state.scratch_flag.len) return INVALID_ELEMENT~;
    bool[] selected=state.scratch_flag[:state.tracked_count]; @stable_clear(selected,selected.len); uint count=0;
    for (uint i=0;i<state.tracked_count;i++)
    {
        TrackedScroll tracked=state.tracked[i]; Path* parent=resolve_path(self,tracked.id)!;
        if (!path_ancestor(parent,child)) continue;
        request_room(scroll_data(tracked.owner)!)!; selected[i]=true; count++;
    }
    for (uint i=0;i<state.tracked_count;i++)
    {
        if (!selected[i]) continue;
        queue_scroll(state.tracked[i].owner,ScrollRequest.KEY,{},0,target,alignment)!!;
    }
    return count;
}
fn ScrollHandle? capture_scroll(Tree* tree, ScrollHandle handle, ulong epoch) @private
{
    ScrollData* data=scroll_data(handle)!;
    if (handle.registry.app != tree.app || handle.registry.app_identity != tree.app_identity) return gpui::WRONG_APP~;
    if (data.staging_tree || (data.bound_tree && data.bound_tree != tree)) return SCROLL_ALREADY_TRACKED~;
    ScrollHandle pin=handle.clone()!;
    data.staging_tree=tree; data.staging_epoch=epoch; return pin;
}
fn void drop_scroll_capture(Tree* tree, ulong epoch, ScrollHandle* handle) @private
{
    if (!handle.registry) return;
    ScrollData* data=scroll_data(*handle)!!;
    if (data.staging_tree == tree && data.staging_epoch == epoch) { data.staging_tree=null; data.staging_epoch=0; }
    handle.release()!!;
}
fn void unbind_scrolls(Tree* tree) @private
{
    State* state=tree.state;
    for (uint i=0;i<state.tracked_count;i++)
    {
        ScrollData* data=scroll_data(state.tracked[i].owner)!!;
        ScrollSnapshot current=state.tracked[i].owner.info()!!;
        data.snapshot.offset=current.offset; data.snapshot.minimum=current.minimum; data.snapshot.maximum=current.maximum;
        data.geometry_stale=state.layout_dirty;
        data.bound_tree=null; data.binding={}; data.snapshot.bound=false;
        state.tracked[i].owner.release()!!; state.tracked[i]={};
    }
    state.tracked_count=0;
}
fn float clamp_scroll(double value, float min, float max) @private
{
    if (value < min) value=min;
    if (value > max) value=max;
    return (float)value;
}
fn double reveal_delta(double start, double size, double viewport, double extent, RevealAlign align) @private
{
    if (align == RevealAlign.START || (align == RevealAlign.NEAREST && size > extent)) return start-viewport;
    if (align == RevealAlign.CENTER) return start+size/2-viewport-extent/2;
    if (align == RevealAlign.END) return start+size-viewport-extent;
    if (start < viewport) return start-viewport;
    if (start+size > viewport+extent) return start+size-viewport-extent;
    return 0;
}
fn void? apply_scroll_requests(Tree* tree,uint scope_root=uint::max) @private
{
    State* state=tree.state;
    foreach (index,&node : state.nodes[:state.node_count])
    {
        if(scope_root!=uint::max && !cache_descendant(state,scope_root,(uint)index))continue;
        if (!node.tracker.registry) continue;
        ScrollData* data=scroll_data(node.tracker)!;
        if(data.list_source_request && data.request!=ScrollRequest.NONE && !node.variable)
        {node.tracker_revision=data.revision;node.tracker_error=NOT_VARIABLE_LIST;}
        if (node.uniform || node.variable)
        {
            Slot* slot=&state.candidate[node.id.slot-1];
            ScrollDelta offset=node.uniform ? node.uniform_plan.offset : node.variable_plan.offset;
            slot.offset=offset.y; slot.offset_x=offset.x;
            continue;
        }
        if (data.bound_tree == tree && data.binding.equals(node.id)) continue;
        ScrollSnapshot saved=node.tracker.info()!; Slot* slot=&state.candidate[node.id.slot-1];
        slot.offset_x=clamp_scroll(saved.offset.x,slot.scroll_min_x,slot.scroll_max_x);
        slot.offset=clamp_scroll(saved.offset.y,slot.scroll_min,slot.scroll_max);
    }
    // Every parent was admitted before its descendants, even when declarations
    // interleave subtrees. Inner requests must settle before outer projection.
    for (uint i=state.node_count;i>0;i--)
    {
        if(scope_root!=uint::max && !cache_descendant(state,scope_root,i-1))continue;
        NodeData* node=&state.nodes[i-1]; if (!node.tracker.registry) continue;
        ScrollData* data=scroll_data(node.tracker)!;
        if ((node.uniform || node.variable) && data.request != ScrollRequest.KEY) continue;
        if (node.variable && (node.variable_pending.anchor || node.variable_pending.end)) continue;
        if (data.request == ScrollRequest.KEY)
        {
            node.tracker_keep=false; fault cleared; node.tracker_error=cleared;
        }
        if (data.request == ScrollRequest.NONE) continue;
        node.tracker_revision=data.revision;
        Slot* slot=&state.candidate[node.id.slot-1];
        if(data.list_source_request && !node.variable){node.tracker_error=NOT_VARIABLE_LIST;continue;}
        if (data.request == ScrollRequest.UNIFORM_ITEM) { node.tracker_error=NOT_UNIFORM_LIST; continue; }
        if (data.request == ScrollRequest.OFFSET)
        {
            slot.offset_x=clamp_scroll(data.requested.x,slot.scroll_min_x,slot.scroll_max_x);
            slot.offset=clamp_scroll(data.requested.y,slot.scroll_min,slot.scroll_max);
            continue;
        }
        if (data.request == ScrollRequest.TOP || data.request == ScrollRequest.BOTTOM)
        {
            slot.offset=data.request == ScrollRequest.TOP ? slot.scroll_min : slot.scroll_max;
            continue;
        }
        NodeData* target;
        if (data.request == ScrollRequest.INDEX || data.request == ScrollRequest.ANCHOR)
        {
            uint index=0;
            for (uint child=node.first_child;child;child=state.nodes[child-1].next_sibling)
            {
                if (index++ == data.index) { target=&state.nodes[child-1]; break; }
            }
            if (!target) { node.tracker_keep=true; continue; }
        }
        else
        {
            foreach (&candidate : state.nodes[:state.node_count]) if (candidate.id.equals(data.target)) { target=candidate; break; }
            if (!target && pending_decoration_target(tree,data.target)) { node.tracker_keep=true; continue; }
            if (!target || !path_ancestor(&node.path,&target.path)) { node.tracker_error=STALE_ELEMENT; continue; }
            if (node.uniform && uniform_decoration_path(node,&target.path)) continue;
        }
        double x=target.layout_bounds.x; double y=target.layout_bounds.y;
        foreach (&ancestor : state.nodes[:state.node_count])
        {
            if ((path_equals(&node.path,&ancestor.path) || path_ancestor(&node.path,&ancestor.path)) && path_ancestor(&ancestor.path,&target.path))
            {
                if (ancestor.uniform && uniform_decoration_path(ancestor,&target.path)) continue;
                Slot current=state.candidate[ancestor.id.slot-1]; x-=current.offset_x;
                y-=(double)current.offset-virtual_base(ancestor);
            }
        }
        ui::Rect viewport=content_bounds(node);
        if (data.request == ScrollRequest.ANCHOR)
        {
            ScrollAxis axis=data.anchor_axis;
            double projected=axis == ScrollAxis.VERTICAL ? y : x;
            double delta=projected-rect_start(viewport,axis)-data.requested.x;
            if (data.anchor_edge == ScrollEdge.END) delta+=rect_extent(target.layout_bounds,axis)-rect_extent(viewport,axis);
            if (axis == ScrollAxis.VERTICAL && slot.scrollable) slot.offset=clamp_scroll((double)slot.offset+delta,slot.scroll_min,slot.scroll_max);
            if (axis == ScrollAxis.HORIZONTAL && slot.scrollable_x) slot.offset_x=clamp_scroll((double)slot.offset_x+delta,slot.scroll_min_x,slot.scroll_max_x);
            continue;
        }
        if (slot.scrollable_x) slot.offset_x=clamp_scroll((double)slot.offset_x+reveal_delta(x,target.layout_bounds.width,viewport.x,viewport.width,data.alignment.x),slot.scroll_min_x,slot.scroll_max_x);
        if (slot.scrollable) slot.offset=clamp_scroll((double)slot.offset+reveal_delta(y,target.layout_bounds.height,viewport.y,viewport.height,data.alignment.y),slot.scroll_min,slot.scroll_max);
    }
}
// publish_scrolls cannot fail, so each tracked container's child snapshot
// buffer grows here first, in the fallible part of commit. Steady frames reuse it.
fn void? reserve_scroll_children(State* state) @private
{
    foreach (&node : state.nodes[:state.node_count])
    {
        if (!node.tracker.registry || node.variable || node.uniform) continue;
        ScrollData* data=scroll_data(node.tracker)!;
        sz count=0;
        for (uint child=node.first_child;child;child=state.nodes[child-1].next_sibling) count++;
        if (count <= data.children.len) continue;
        sz next=data.children.len*2 > count ? data.children.len*2 : count;
        if (next < 16) next=16;
        data.children=alloc::realloc_array_try(mem,data.children.ptr,ScrollChild,next)!;
    }
}
fn void publish_scrolls(Tree* tree) @private
{
    State* state=tree.state; unbind_scrolls(tree);
    foreach (&node : state.nodes[:state.node_count])
    {
        if (!node.tracker.registry) continue;
        ScrollData* data=scroll_data(node.tracker)!!; Slot slot=state.candidate[node.id.slot-1];
        bool source_reveal=node.variable && list_request(node,data)==ScrollRequest.LIST_REVEAL;
        ui::list::Position reveal_anchor;
        bool retain_reveal=node.variable && retained_list_anchor(data,node.variable_capture.data,&reveal_anchor);
        if(source_reveal){reveal_anchor=resolve_list_reveal(node,data)!!;retain_reveal=true;}
        if(retain_reveal)
        {
            ui::list::Data* fresh=node.variable_capture.data;
            double prefix=variable_prefix(fresh,reveal_anchor.index);
            if(!source_reveal)reveal_anchor.offset=(double)slot.offset-prefix;
            double pixels=prefix+reveal_anchor.offset;
            retain_reveal=math::is_finite(pixels) && (float)pixels==slot.offset && reveal_anchor.offset>=0 &&
                (reveal_anchor.index==fresh.count ? reveal_anchor.offset==0:reveal_anchor.offset<=fresh.items[reveal_anchor.index].size.height) &&
                !(node.variable_behavior.mode==ListFollowMode.TAIL && node.variable_behavior.following) && node.variable_behavior.bottom_shift==0;
        }
        data.bound_tree=tree; data.binding=node.id; data.staging_tree=null; data.staging_epoch=0;
        data.geometry_stale=false;
        data.variable=node.variable;
        if(node.variable)
        {
            data.variable_model=node.variable_capture.owner.downgrade()!!;
            data.list_bounds=node.bounds;data.list_padding=node.layout_padding;data.list_insets=node.layout_insets.content;data.list_alignment=node.variable_options.alignment;
            if(data.list_drag_identity!=node.variable_capture.data.identity || data.list_drag_reset!=node.variable_capture.data.reset_revision)data.list_dragging=false;
            data.list_reveal_anchor_known=retain_reveal;
            if(retain_reveal)
            {
                data.list_reveal_anchor=reveal_anchor;
                data.list_request_identity=node.variable_capture.data.identity;data.list_request_reset=node.variable_capture.data.reset_revision;
            }
        }
        else {data.variable_model={};data.list_dragging=false;}
        mem::free(data.variable_data); data.variable_data=node.variable_snapshot; node.variable_snapshot=null;
        data.variable_info=node.variable ? (VariableListInfo){node.variable_capture.data.count,node.variable_plan.first,node.variable_plan.end,node.variable_width,node.variable_capture.data.revision,
            node.variable_capture.data.tree[1].summary.unknown,node.variable_capture.data.tree[1].summary.height,node.variable_capture.provisional,node.variable_pending} : (VariableListInfo){};
        data.variable_pending=node.variable_pending;
        if(node.variable)variable_commit_behavior(node,data,&slot);
        data.variable_pending_revision=node.variable && (node.variable_pending.anchor || node.variable_pending.end) && node.tracker_keep ? node.tracker_revision : 0;
        data.uniform=node.uniform;
        if (node.uniform)
        {
            data.uniform_history=true; data.last_uniform_flipped=node.uniform_spec.flipped;
            data.last_uniform_height=uniform_extent(node.uniform_spec);
            data.last_uniform_viewport=content_bounds(node).height;
        }
        data.uniform_info=node.uniform ? (UniformListInfo){node.uniform_spec,node.uniform_plan.first,node.uniform_plan.end,node.uniform_measurement,node.uniform_options,node.uniform_content_width} : (UniformListInfo){};
        data.viewport=content_bounds(node);
        fault previous=data.snapshot.error;
        data.snapshot={.offset={slot.offset_x,slot.offset},.minimum={slot.scroll_min_x,slot.scroll_min},.maximum={slot.scroll_max_x,slot.scroll_max},
            .horizontal=slot.scrollable_x,.vertical=slot.scrollable,.bound=true,.error=previous};
        data.snapshot.estimated=node.variable && node.variable_capture.data.tree[1].summary.measured < node.variable_capture.data.count;
        if (node.tracker_revision)
        {
            data.snapshot.error=node.tracker_error;
            if (!node.tracker_keep && data.revision == node.tracker_revision) data.request=ScrollRequest.NONE;
        }
        if (node.variable) { data.snapshot.children=node.variable_capture.data.count; }
        else if (node.uniform) { data.snapshot.children=node.uniform_spec.count; }
        else
        {
            for (uint child=node.first_child;child;child=state.nodes[child-1].next_sibling)
            {
                NodeData* item=&state.nodes[child-1]; data.children[data.snapshot.children++]={item.id,item.bounds};
            }
        }
        state.tracked[state.tracked_count++]={node.tracker.take(),node.id};
    }
}
