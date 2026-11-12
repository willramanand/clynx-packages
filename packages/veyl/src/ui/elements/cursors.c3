// Coarse cursor inference from committed interactive hits/editor fields. This
// does not implement upstream's full explicit cursor-style request stack.
module ui::elements;
import platform::windowing, std::math;
fn windowing::CursorStyle? Tree.cursor_at(&self,float x,float y)
{
    State* state=validate_tree(self)!;
    if (state.active) return FRAME_BUSY~;
    if (state.layout_dirty) return STALE_LAYOUT~;
    if (!math::is_finite(x) || !math::is_finite(y)) return INVALID_ELEMENT~;
    Hit hit=hit_at(state.hits[:state.hit_count],x,y);
    if (!hit.id.slot) return windowing::CursorStyle.ARROW;
    foreach (entry : state.focus_entries[:state.focus_count])
        if (entry.id.equals(hit.id) && entry.editable) return windowing::CursorStyle.IBEAM;
    return hit.action ? windowing::CursorStyle.POINTING_HAND : windowing::CursorStyle.ARROW;
}
