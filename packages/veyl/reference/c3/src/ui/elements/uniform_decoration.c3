// Original C3 adaptation of GPUI UniformListDecoration compute/prepaint/paint.
// Zed f0d896f2c18a543335eb155f729d36b624695591, uniform_list.rs,
// blob ad31cda493de9cbd6b7bc9a8bca60fa7288ac48e. No Rust text copied.
module ui::elements;
import ui, std::math;
const UNIFORM_DECORATIONS=(Key)ulong::max;
struct UniformDecoration
{
    uint first, end, count; // logical visible half-open range, excludes overscan
    float item_height, content_width;
    ui::Rect viewport; // local {0,0,width,height}; ancestors do not change it
    ScrollDelta offset;
    bool flipped;
}
fn ui::Rect? UniformDecoration.row_bounds(self, uint index)
{
    if (index >= self.count) return STALE_ELEMENT~;
    if (!math::is_finite(self.item_height) || self.item_height <= 0 || !math::is_finite(self.content_width) || self.content_width < 0 ||
        !math::is_finite(self.offset.x) || !math::is_finite(self.offset.y)) return INVALID_ELEMENT~;
    uint physical=self.flipped ? self.count-1-index : index;
    double y=(double)physical*self.item_height-self.offset.y;
    if (!math::is_finite(y) || y > (double)math::FLOAT_MAX || y < -(double)math::FLOAT_MAX) return INVALID_ELEMENT~;
    return {-self.offset.x,(float)y,self.content_width,self.item_height};
}
fn bool uniform_decoration_path(NodeData* owner, Path* target) @private =>
    path_ancestor(&owner.path,target) && target.keys[owner.path.depth] == UNIFORM_DECORATIONS;
fn bool pending_decoration_path(State* state, Path* path) @private
{
    foreach (&node : state.nodes[:state.node_count])
    { if (node.uniform_deco_root && !node.uniform_deco_ready && path_ancestor(&node.path,path)) return true; }
    return false;
}
fn bool pending_decoration_target(Tree* tree, ElementId target) @private
{
    Path*? path=resolve_path(tree,target);
    if (catch path) return false;
    return pending_decoration_path(tree.state,path);
}
fn Node? Frame.uniform_decoration(self, Node list, Key key)
{
    State* state=require_phase(self,Phase.BUILD)!; NodeData* owner=validate_node(self,list)!;
    confine_tooltip(state,list.index)!;
    if (!owner.uniform || owner.uniform_planned) return WRONG_PHASE~;
    if (!key) return INVALID_ELEMENT~;
    if (state.uniform_build && !path_equals(&state.nodes[state.uniform_row].path,&owner.path) &&
        !path_ancestor(&state.nodes[state.uniform_row].path,&owner.path)) return WRONG_PHASE~;
    bool previous=state.uniform_wrapper; state.uniform_wrapper=true;
    defer state.uniform_wrapper=previous;
    if (!owner.uniform_deco_group_index && ((sz)state.node_count+2 > state.limits.nodes || owner.path.depth+2 > state.limits.depth)) return CAPACITY~;
    if (!owner.uniform_deco_group_index)
    {
        Node group=self.add(list,box(UNIFORM_DECORATIONS,0).column(0,0).absolute().clip())!;
        state.nodes[group.index].uniform_deco_group=true;
        owner.uniform_deco_group_index=group.index+1;
    }
    Node group={self,owner.uniform_deco_group_index-1};
    Node result=self.add(group,box(key,0).width(percent(1)).height(percent(1)).column(0,0).absolute().clip())!;
    NodeData* node=&state.nodes[result.index];
    node.uniform_deco_root=true; node.uniform_deco_owner=list.index+1;
    return result;
}
fn UniformDecoration? begin_uniform_decoration(Frame frame, Node root) @private
{
    State* state=validate_frame(frame)!;
    if(state.phase!=Phase.LAYOUT && state.phase!=Phase.PREPAINT)return WRONG_PHASE~;
    NodeData* node=validate_node(frame,root)!;
    if (!node.uniform_deco_root || node.uniform_deco_started || state.uniform_build) return WRONG_PHASE~;
    if(state.phase==Phase.LAYOUT && cached_composition(state))prepare_cached_decorations(frame,state,root.index)!;
    state=require_phase(frame,Phase.PREPAINT)!;
    node.uniform_deco_started=true;
    NodeData* owner=&state.nodes[node.uniform_deco_owner-1];
    Slot slot=state.candidate[owner.id.slot-1];
    ui::Rect area=content_bounds(owner); UniformDecoration context;
    context.count=owner.uniform_spec.count; context.item_height=owner.uniform_spec.item_height;
    context.content_width=owner.uniform_content_width; context.viewport={0,0,area.width,area.height};
    context.offset={slot.offset_x,slot.offset}; context.flipped=owner.uniform_spec.flipped;
    uniform_range(owner.uniform_spec,slot.offset,context.viewport,&context.first,&context.end);
    if (context.flipped)
    {
        uint first=context.count-context.end; context.end=context.count-context.first; context.first=first;
    }
    state.phase=Phase.BUILD; state.uniform_build=true; state.uniform_row=root.index;
    return context;
}
// Declare during BUILD; compute after model prepaint. The caller performs another
// prepaint after this scope (and any nested list row scopes), then paint/commit.
macro void? Frame.@decorate_uniform(self, Node root; @body(UniformDecoration context, Node overlay))
{
    UniformDecoration context=begin_uniform_decoration(self,root)!;
    State* state=validate_frame(self)!;
    defer
    {
        state.uniform_build=false; state.uniform_wrapper=false;
        if (state.active && state.epoch == self.epoch && state.phase == Phase.BUILD) state.phase=Phase.LAYOUT;
    }
    Node overlay=root;
    if (context.count) @body(context,overlay);
    state.uniform_build=false;
    self.layout()!;
    state.nodes[root.index].uniform_deco_ready=true;
}
