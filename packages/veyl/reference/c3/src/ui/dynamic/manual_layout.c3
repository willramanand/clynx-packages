// Manual roots preserve their authored root style and accept actual per-axis
// definite/min/max-content spaces through the same checked native layout bridge.
module ui::elements;
import ui,ui::layout,ui::layout::measured,ui::dynamic @public,std::math;
alias ly=module ui::layout;
fn ly::Size? manual_layout_root(Frame frame,Node root,ly::SpaceSize available) @private
{
    State* state=validate_frame(frame)!;
    if (state.phase!=Phase.BUILD && state.phase!=Phase.LAYOUT) return WRONG_PHASE~;
    (void)require_phase(frame,state.phase)!; (void)validate_node(frame,root)!;
    available.validate()!;
    prepare_customs(state)!; prepare_content(state)!;
    state.layout_engine.clear()!;
    LayoutPass pass=begin_layout_pass(state);
    pass.root=root.index;pass.manual_root=true;
    ly::LayoutId id=request_frame_node(&pass,root.index)!;
    measured::compute{LayoutPass}(state.layout_engine,id,available,&pass,&frame_measure)!;
    for (uint index=0;index<state.node_count;index++)
    {
        if (!state.layout_included[index]) continue;
        ly::Bounds bounds=state.layout_engine.bounds(state.layout_ids[index])!;
        NodeData* node=&state.nodes[index]; node.bounds={bounds.x,bounds.y,bounds.width,bounds.height};
        if (!finite_rect(node.bounds)) return INVALID_ELEMENT~;
        node.layout_bounds=node.bounds;
        node.layout_insets=state.layout_engine.box_insets(state.layout_ids[index])!;
        node.layout_padding=math::max(0.0f,math::ceil(node.style.padding-0.5f));
    }
    finish_frame_subtree(state,root.index)!;
    state.phase=Phase.LAYOUT;
    ui::Rect bounds=state.nodes[root.index].bounds; return {bounds.width,bounds.height};
}
fn void? preflight_manual_offset(Frame frame,ui::dynamic::ManualPoint origin) @private
{
    State* state=require_phase(frame,Phase.LAYOUT)!;
    if (!math::is_finite(origin.x) || !math::is_finite(origin.y) || math::abs(origin.x)>1000000 || math::abs(origin.y)>1000000) return ui::dynamic::INVALID_MANUAL_OPTIONS~;
    for (uint index=1;index<state.node_count;index++)
    {
        ui::Rect bounds=state.nodes[index].layout_bounds; bounds.x+=origin.x; bounds.y+=origin.y;
        if (!finite_rect(bounds)) return ui::dynamic::INVALID_MANUAL_OPTIONS~;
    }
}
fn void apply_manual_offset(Frame frame,ui::dynamic::ManualPoint origin) @private
{
    State* state=frame.tree.state;
    for (uint index=1;index<state.node_count;index++)
    { state.nodes[index].layout_bounds.x+=origin.x; state.nodes[index].layout_bounds.y+=origin.y; }
}
