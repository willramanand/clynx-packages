// Source-informed absolute anchored subtree placement. Measured container extent
// (including its own padding) replaces GPUI's unstyled child-union wrapper.
module ui::elements;
import ui,ui::anchored,std::math;
alias anchored=module ui::anchored;
struct AnchoredRecord @private { anchored::Options options; bool enabled; }
fn Node? Frame.anchored(self,Node parent,Element description,anchored::Options options={})
{
    (void)require_phase(self,Phase.BUILD)!;
    options.validate()!;
    if (!description.is_container) return INVALID_ELEMENT~;
    description.placement=Placement.ABSOLUTE;
    Node node=self.add(parent,description)!;
    validate_frame(self)!!.nodes[node.index].anchored={options,true}; return node;
}
fn void? Frame.set_anchor(self,Node node,anchored::Options options)
{
    State* state=validate_frame(self)!;
    if (state.phase!=Phase.BUILD && state.phase!=Phase.LAYOUT) return WRONG_PHASE~;
    (void)require_phase(self,state.phase)!;
    NodeData* data=validate_node(self,node)!;
    confine_tooltip(state,node.index)!;
    options.validate()!;
    if (!data.style.is_container || (state.phase==Phase.LAYOUT && data.style.placement!=Placement.ABSOLUTE)) return INVALID_ELEMENT~;
    data.style.placement=Placement.ABSOLUTE; data.anchored={options,true};
}
fn Node? ComposeContext.anchored(self,Element description,anchored::Options options={})
{ return self.frame.anchored(self.root()!,description,options); }
fn void? place_anchored_region(State* state,uint index,ScrollDelta* shift) @private
{
    NodeData* node=&state.nodes[index]; if (!node.anchored.enabled) return;
    anchored::Result placement=anchored::fit(node.anchored.options,node.bounds,state.nodes[0].layout_bounds)!;
    node.bounds=placement.bounds;
    shift.x-=placement.translation.x; shift.y-=placement.translation.y;
    if (!math::is_finite(shift.x) || !math::is_finite(shift.y)) return anchored::INVALID_ANCHOR~;
}
