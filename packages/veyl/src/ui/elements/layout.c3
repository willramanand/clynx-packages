module ui::elements;
import ui, std::math, text;
import ui::list @public;

fn float bounded(Length length, float value) @private
{
    if (!length.constrained) return value;
    if (value < length.min) return length.min;
    return value > length.max ? length.max : value;
}
fn float? resolve_length(Length length, float intrinsic, float available, bool intrinsic_pass = false) @private
{
    double value = intrinsic;
    if (length.kind == Sizing.PIXELS) value = length.value;
    if (length.kind == Sizing.REM) value = (double)length.value*ui::layout::DEFAULT_OPTIONS.rem_size;
    if (length.kind == Sizing.PERCENT) value = intrinsic_pass ? 0 : (double)length.value * available;
    // Reject overflow even if a max constraint could conceal an invalid calculation.
    if (!math::is_finite(value) || value > (double)math::FLOAT_MAX || value < 0) return INVALID_ELEMENT~;
    return bounded(length, (float)value);
}
fn ui::Rect content_bounds(NodeData* node) @private
{
    float width = node.bounds.width - node.layout_insets.content.left - node.layout_insets.content.right;
    float height = node.bounds.height - node.layout_insets.content.top - node.layout_insets.content.bottom;
    return {node.bounds.x + node.layout_insets.content.left, node.bounds.y + node.layout_insets.content.top,
            width > 0 ? width : 0, height > 0 ? height : 0};
}
