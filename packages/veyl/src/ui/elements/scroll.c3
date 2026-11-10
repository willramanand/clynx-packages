module ui::elements;
import ui, std::math;

fn ScrollInfo? Tree.scroll_info(&self, ElementId id)
{
    Slot* slot = resolve(self, id)!;
    if (!slot.scrollable) return NOT_SCROLLABLE~;
    return {slot.offset, slot.scroll_max, slot.scroll_min};
}
// Positive pixels move content up. Unconsumed distance bubbles to scroll ancestors.
fn ScrollResult? Tree.scroll(&self, float x, float y, float delta)
{
    State* state = validate_tree(self)!;
    if (state.active) return FRAME_BUSY~;
    if (!math::is_finite(x) || !math::is_finite(y) || !math::is_finite(delta)) return INVALID_ELEMENT~;
    if (state.layout_dirty) return STALE_LAYOUT~;
    uint target = 0;
    for (uint i = state.scroll_count; i > 0; i--)
    {
        if (state.scroll_regions[i - 1].bounds.contains(x, y)) { target = i; break; }
    }
    double remaining = delta;
    double consumed = 0;
    while (target && remaining)
    {
        ScrollRegion region = state.scroll_regions[target - 1];
        Slot* slot = resolve(self, region.id)!;
        double offset = (double)slot.offset + remaining;
        if (offset < slot.scroll_min) offset = slot.scroll_min;
        if (offset > slot.scroll_max) offset = slot.scroll_max;
        float next = (float)offset;
        double moved = (double)next - (double)slot.offset;
        slot.offset = next;
        // Float storage can round a small step up by an ULP. Charge at most the
        // supplied input distance so the residual cannot reverse direction.
        if ((remaining > 0 && moved > remaining) || (remaining < 0 && moved < remaining)) moved = remaining;
        consumed += moved; remaining -= moved;
        target = region.parent;
    }
    if (consumed)
    {
        retire_chords(state);
        state.layout_dirty = true;
        state.armed = {}; state.armed_action = (ui::Action)0;
        self.app.invalidate()!;
        state.key_arm = {};
    }
    return {(float)consumed, (float)remaining};
}
