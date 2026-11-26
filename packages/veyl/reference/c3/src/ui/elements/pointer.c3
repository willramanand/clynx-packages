module ui::elements;
import ui, std::math;
// Retain capture/arming while clearing hover until the next client move. Valid
// layout/hit coordinates are bounded far inside this finite outside sentinel.
fn ui::Action? Tree.pointer_leave(&self)
{
    State* state=validate_tree(self)!;
    if (state.active) return FRAME_BUSY~;
    state.pointer.x=-float::max; state.pointer.y=-float::max;
    refresh_mouse_test(state);
    self.app.invalidate()!; return (ui::Action)0;
}

fn ui::Action? Tree.pointer(&self, Pointer pointer)
{
    State* state = validate_tree(self)!;
    if (state.active) return FRAME_BUSY~;
    if (!math::is_finite(pointer.x) || !math::is_finite(pointer.y)) return INVALID_ELEMENT~;
    if (pointer.pressed || pointer.cancelled) retire_chords(state);
    if (pointer.x != state.pointer.x || pointer.y != state.pointer.y || pointer.down != state.pointer.down || pointer.pressed || pointer.released || pointer.cancelled) self.app.invalidate()!;
    state.pointer = pointer;
    refresh_mouse_test(state);
    if (state.layout_dirty) return (ui::Action)0;
    if (!state.window_active) return (ui::Action)0;
    if (pointer.cancelled || (!pointer.down && !pointer.released))
    {
        state.armed = {}; state.armed_action = (ui::Action)0;
    }
    Hit hit = hit_at(state.hits[:state.hit_count], pointer.x, pointer.y);
    if (!pointer_reaches(state, hit.id)) hit = {};
    if (pointer.pressed && !pointer.cancelled)
    {
        state.key_arm = {};
        FocusEntry focus = focus_entry(state.focus_entries[:state.focus_count],hit.id);
        if (focus_allowed(state,focus.id)) self.focus(focus.id)!;
        state.pointer = pointer;
        state.armed = hit.id; state.armed_action = hit.action;
    }
    ui::Action action = (ui::Action)0;
    if (pointer.released)
    {
        ElementId armed = state.armed;
        ui::Action armed_action = state.armed_action;
        state.armed = {}; state.armed_action = (ui::Action)0;
        if (hit.action && hit.id.equals(armed) && hit.action == armed_action)
        {
            Slot* slot = resolve(self, armed)!;
            if (slot.activations == ulong::max) return GENERATION_EXHAUSTED~;
            slot.activations++;
            action = hit.action;
        }
    }
    return action;
}
// Occlusion: a legacy action hit counts only while its element hitbox is
// hovered (pinned Div click listeners check hitbox.is_hovered).
fn bool pointer_reaches(State* state, ElementId id) @private
{
    if (!id.slot || !state.hitboxes) return true;
    Hitbox? box = committed_hitbox(state, id);
    if (catch box) return true;
    return hovered_in(state.hitboxes, &state.hitboxes.mouse_test, box.id, true);
}
