// Original C3 built-in positioning. The containing block is always the direct
// parent's content box; this is not CSS containing-block/stacking-context parity.
module ui::elements;
import ui, std::math;

fn bool valid_inset(Inset inset) @private => !inset.present ||
    ((inset.length.kind == Sizing.PIXELS || inset.length.kind == Sizing.PERCENT) &&
    math::is_finite(inset.length.value) && !inset.length.constrained);
fn bool valid_position(Element e) @private => e.placement >= Placement.FLOW && e.placement <= Placement.ABSOLUTE &&
    valid_inset(e.insets.left) && valid_inset(e.insets.top) && valid_inset(e.insets.right) && valid_inset(e.insets.bottom) &&
    (e.placement != Placement.FLOW || !(e.insets.left.present || e.insets.top.present || e.insets.right.present || e.insets.bottom.present));

fn uint flow_start(State* state, uint child) @private
{
    while (child && state.nodes[child - 1].style.placement == Placement.ABSOLUTE) child = state.nodes[child - 1].next_sibling;
    return child;
}
fn uint first_flow(State* state, NodeData* parent) @private => flow_start(state, parent.first_child);
fn uint flow_next(State* state, uint child) @private => flow_start(state, state.nodes[child - 1].next_sibling);

fn double? inset_value(Inset inset, float available) @private
{
    if (!inset.present) return 0;
    double value = inset.length.value;
    if (inset.length.kind == Sizing.PERCENT) value *= available;
    if (!math::is_finite(value) || value > (double)math::FLOAT_MAX || value < -(double)math::FLOAT_MAX) return INVALID_ELEMENT~;
    return value;
}
fn void? relative_position(NodeData* node, ui::Rect area) @private
{
    if (node.style.placement != Placement.RELATIVE) return;
    Insets offsets = node.style.insets;
    double x = offsets.left.present ? inset_value(offsets.left, area.width)! : -inset_value(offsets.right, area.width)!;
    double y = offsets.top.present ? inset_value(offsets.top, area.height)! : -inset_value(offsets.bottom, area.height)!;
    node.bounds.x = (float)((double)node.bounds.x + x);
    node.bounds.y = (float)((double)node.bounds.y + y);
}
fn float? anchored_size(Length length, float intrinsic, float available, Inset start, Inset end) @private
{
    if (length.kind != Sizing.CONTENT || !start.present || !end.present) return resolve_length(length, intrinsic, available);
    double value = (double)available - inset_value(start, available)! - inset_value(end, available)!;
    if (!math::is_finite(value) || value > (double)math::FLOAT_MAX) return INVALID_ELEMENT~;
    return bounded(length, value > 0 ? (float)value : 0);
}
fn void? absolute_position(State* state, uint child, ui::Rect area) @private
{
    NodeData* node = &state.nodes[child - 1];
    Insets offsets = node.style.insets;
    node.bounds = {.width = anchored_size(node.style.width_size, node.intrinsic_width, area.width, offsets.left, offsets.right)!,
        .height = anchored_size(node.style.height_size, node.intrinsic_height, area.height, offsets.top, offsets.bottom)!};
    bool stretched_cross = node.style.is_row ? offsets.top.present && offsets.bottom.present : offsets.left.present && offsets.right.present;
    resolve_wrapped_cross(state, child, stretched_cross)!;
    double x = offsets.left.present ? inset_value(offsets.left, area.width)! :
        (offsets.right.present ? (double)area.width - inset_value(offsets.right, area.width)! - node.bounds.width : 0);
    double y = offsets.top.present ? inset_value(offsets.top, area.height)! :
        (offsets.bottom.present ? (double)area.height - inset_value(offsets.bottom, area.height)! - node.bounds.height : 0);
    node.bounds.x = (float)((double)area.x + x);
    node.bounds.y = (float)((double)area.y + y);
    if (!finite_rect(node.bounds)) return INVALID_ELEMENT~;
}
