// Descriptor validation and checked numeric admission; positioning uses Taffy.
module ui::elements;
import ui, std::math;

fn bool valid_inset(Inset inset) @private => !inset.present ||
    ((inset.length.kind == Sizing.PIXELS || inset.length.kind == Sizing.PERCENT || inset.length.kind == Sizing.REM) &&
    math::is_finite(inset.length.value) && !inset.length.constrained);
fn bool valid_position(Element e) @private => e.placement >= Placement.FLOW && e.placement <= Placement.ABSOLUTE &&
    valid_inset(e.insets.left) && valid_inset(e.insets.top) && valid_inset(e.insets.right) && valid_inset(e.insets.bottom) &&
    (e.placement != Placement.FLOW || !(e.insets.left.present || e.insets.top.present || e.insets.right.present || e.insets.bottom.present));

fn double? inset_value(Inset inset, float available) @private
{
    if (!inset.present) return 0;
    double value = inset.length.value;
    if (inset.length.kind == Sizing.PERCENT) value *= available;
    if (inset.length.kind == Sizing.REM) value *= ui::layout::DEFAULT_OPTIONS.rem_size;
    if (!math::is_finite(value) || value > (double)math::FLOAT_MAX || value < -(double)math::FLOAT_MAX) return INVALID_ELEMENT~;
    return value;
}
