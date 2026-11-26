module ui::elements;
import input, std::math;
// Layout, hits, scrolling and editor geometry use logical pixels. Only final
// quads, Atlas texels and OS text-input caret geometry use device pixels.
fn float? Tree.scale(&self) => validate_tree(self)!.device_scale;
fn void? Tree.set_scale(&self,float value)
{
    State* state=validate_tree(self)!;
    if (state.active) return FRAME_BUSY~;
    if (!math::is_finite(value) || value<=0 || value>8) return INVALID_ELEMENT~;
    if (state.device_scale==value) return;
    state.device_scale=value; state.layout_dirty=true;
    self.app.invalidate()!;
}
// Apply exactly once at the raw host input boundary; wheel deltas are units,
// and resize extents remain raw client device pixels for host bookkeeping.
fn input::Event? Tree.logical_event(&self,input::Event event)
{
    float scale=self.scale()!;
    if (!event.valid()) return input::INVALID_EVENT~;
    switch (event.kind)
    {
        case MOVE: case PRESS: case RELEASE: case WHEEL: case WHEEL_HORIZONTAL: case LEAVE:
            event.x/=scale; event.y/=scale;
        default:
    }
    return event;
}
