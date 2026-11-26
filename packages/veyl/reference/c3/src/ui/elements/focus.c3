// Original C3 keyed-focus adaptation. Reference: pinned GPUI window.rs focus and
// dispatch concepts. This is not its full focus tree or key-binding engine.
module ui::elements;
import input, input::listeners, ui, gpui @public;

fn FocusEntry focus_entry(FocusEntry[] entries, ElementId id) @private
{
    foreach (entry : entries) if (entry.id.equals(id)) return entry;
    return {};
}
fn void cancel_held(State* state) @private
{
    state.armed = {}; state.armed_action = (ui::Action)0; state.key_arm = {};
    state.pointer.down = false;
}
fn void? Tree.focus(&self, ElementId id)
{
    State* state = validate_tree(self)!;
    if (state.active) return FRAME_BUSY~;
    if (state.layout_dirty) return STALE_LAYOUT~;
    if (id.slot)
    {
        (void)resolve(self, id)!;
        if (!focus_entry(state.focus_entries[:state.focus_count], id).id.slot) return NOT_FOCUSABLE~;
    }
    if(state.focus_disabled)return;
    if (!focus_allowed(state,id)) return FOCUS_TRAPPED~;
    gpui::WeakFocusHandle owner=tracked_focus(state,id);
    if (!state.focused.equals(id) || !gpui::same_focus_weak(state.logical_focus,owner))
    {
        focus_boundary(state,id); self.app.invalidate()!;
    }
}
fn ElementId? Tree.focused(&self) => validate_tree(self)!.focused;
fn void? Tree.window_focus(&self, bool active)
{
    State* state = validate_tree(self)!;
    if (state.active) return FRAME_BUSY~;
    retire_chords(state); cancel_held(state); state.window_active = active; self.app.invalidate()!;
}
fn void? Tree.invalidate_layout(&self)
{
    State* state = validate_tree(self)!;
    if (state.active) return FRAME_BUSY~;
    retire_chords(state); cancel_held(state); state.layout_dirty = true; self.app.invalidate()!;
}
struct KeyOutcome {ui::Action action;bool handled;}
// Recognition belongs to the executing default branch, including accepted
// no-op repeats. It is not inferred from action emission or focus differences.
fn KeyOutcome? Tree.key_outcome(&self, input::Key key, bool down, bool repeat = false, input::Modifiers modifiers = (input::Modifiers)0)
{return key_outcome_impl(self,key,down,repeat,modifiers);}
fn KeyOutcome? key_outcome_impl(Tree* self,input::Key key,bool down,bool repeat,input::Modifiers modifiers,bool preserve_pending=false) @private
{
    State* state = validate_tree(self)!;
    if(state.key_consumer && !state.key_consumer_access)return FRAME_BUSY~;
    if (state.active) return FRAME_BUSY~;
    if (!input::known_key(key) || key == input::Key.NONE || !input::valid_modifiers(modifiers)) return input::INVALID_EVENT~;
    if (state.layout_dirty) return STALE_LAYOUT~;
    if (!state.window_active) return {};
    if (down && !preserve_pending && state.chords.resolver.buffered.count) retire_chords(state);
    if ((uint)modifiers & ((uint)input::CONTROL | (uint)input::ALT | (uint)input::SUPER | (uint)input::FUNCTION))
    {
        state.key_arm = {}; return {};
    }
    if (key == input::Key.ESCAPE)
    {
        if (down) { retire_chords(state); cancel_held(state); self.app.invalidate()!; }
        return {.handled=down};
    }
    if (key == input::Key.TAB)
    {
        if (!down || repeat || (!state.focus_count && !state.focus_trap_count)) return {};
        self.app.invalidate()!;
        bool reverse = (bool)((uint)modifiers & (uint)input::SHIFT);
        tab_scope_focus(state,reverse);
        return {.handled=true};
    }
    if (!input::enter_key(key) && key != input::Key.SPACE) return {};
    FocusEntry focused = focus_entry(state.focus_entries[:state.focus_count], state.focused);
    if (focused.editable) { state.key_arm = {}; return {}; }
    if (down)
    {
        if (!repeat && state.key_arm.key == input::Key.NONE && focused.action)
        {
            state.armed = {}; state.armed_action = (ui::Action)0;
            state.key_arm = {focused.id, focused.action, key}; self.app.invalidate()!;
        }
        return {.handled=(bool)focused.action};
    }
    if (state.key_arm.key != key) return {};
    KeyArm arm = state.key_arm; state.key_arm = {}; self.app.invalidate()!;
    if (!focused.action || !focused.id.equals(arm.id) || focused.action != arm.action) return {.handled=true};
    Slot* slot = resolve(self, focused.id)!;
    if (slot.activations == ulong::max) return GENERATION_EXHAUSTED~;
    slot.activations++;
    return {focused.action,true};
}
// Existing callers keep the action-only contract.
fn ui::Action? Tree.key(&self,input::Key key,bool down,bool repeat=false,input::Modifiers modifiers=(input::Modifiers)0)
{return self.key_outcome(key,down,repeat,modifiers)!.action;}
// Internal completion after raw listeners have issued default authority.
fn KeyOutcome? complete_key_default(Tree* tree,input::Event event,listeners::DefaultToken token,bool preserve_pending=false) @private
{
    if(!event.valid() || (event.kind!=input::Kind.KEY_DOWN && event.kind!=input::Kind.KEY_UP))return input::INVALID_EVENT~;
    if(!consume_listener_default(tree,token,event.kind)!)return {};
    if(event.kind==input::Kind.KEY_DOWN && event.key_text.mode==input::KeyTextMode.PREFER_CHARACTER)return {};
    return key_outcome_impl(tree,event.key,event.kind==input::Kind.KEY_DOWN,event.repeat,event.modifiers,preserve_pending);
}
fn void? paint_focus(State* state, NodeData* node) @private
{
    ElementId focused=candidate_focus_target(state);
    if (!state.window_active || !node.id.equals(focused)) return;
    FocusEntry entry = focus_entry(state.candidate_focus[:state.candidate_focus_count], focused);
    if (!entry.id.slot) return;
    ui::Rect r = entry.bounds;
    float thickness = r.width < 4 || r.height < 4 ? 1 : 2;
    if (thickness > r.width) thickness = r.width;
    if (thickness > r.height) thickness = r.height;
    ui::Color color = node.style.has_focus_color ? node.style.focus_color : ui::rgb(0xf3ca65);
    if (node.style.has_corners)
    {
        float edge=node.bounds.width<4 || node.bounds.height<4 ? 1 : 2;
        state.staging.border(node.bounds,color,ui::border_widths(edge,edge,edge,edge),node.style.corner_radii)!;
        return;
    }
    if (node.style.corner_radius)
    {
        float edge = node.bounds.width < 4 || node.bounds.height < 4 ? 1 : 2;
        state.staging.rounded(node.bounds, color, node.style.corner_radius, edge)!;
        return;
    }
    state.staging.quad({r.x, r.y, r.width, thickness}, color)!;
    state.staging.quad({r.x, r.y + r.height - thickness, r.width, thickness}, color)!;
    state.staging.quad({r.x, r.y, thickness, r.height}, color)!;
    state.staging.quad({r.x + r.width - thickness, r.y, thickness, r.height}, color)!;
}
fn ui::Action? Tree.dispatch(&self,input::Event event) => self.dispatch_event(event)!.action;
fn ui::Action? dispatch_default(Tree* self, input::Event event) @private
{
    if (!event.valid()) return input::INVALID_EVENT~;
    State* state = validate_tree(self)!;
    if (state.active) return FRAME_BUSY~;
    switch (event.kind)
    {
        case input::Kind.MOVE:
            bool down=event.pressed_button==input::MouseButton.LEFT || (event.pressed_button==input::MouseButton.NONE && state.pointer.down);
            return self.pointer({event.x, event.y, false, false, down, false});
        case input::Kind.PRESS:
            if (!event.primary()) return (ui::Action)0;
            return self.pointer({event.x, event.y, true, false, true, false});
        case input::Kind.RELEASE:
            if (!event.primary()) return (ui::Action)0;
            return self.pointer({event.x, event.y, false, true, false, false});
        case input::Kind.LEAVE: return self.pointer_leave();
        case input::Kind.WHEEL:
            if(event.scroll.enabled){(void)self.dispatch_scroll(event.scroll_event()!)!;break;}
            (void)self.scroll(event.x, event.y, -event.delta * 48)!;
            state.pointer.x = event.x; state.pointer.y = event.y;
        case input::Kind.WHEEL_HORIZONTAL:
            if(event.scroll.enabled){(void)self.dispatch_scroll(event.scroll_event()!)!;break;}
            (void)self.scroll_horizontal(event.x, event.y, event.delta * 48)!;
            state.pointer.x = event.x; state.pointer.y = event.y;
        case input::Kind.CANCEL: case input::Kind.KEYBOARD_LAYOUT:
            retire_chords(state); cancel_held(state); self.app.invalidate()!;
        case input::Kind.KEY_DOWN:
            if (event.key_text.mode == input::KeyTextMode.PREFER_CHARACTER) return (ui::Action)0;
            return self.key(event.key, true, event.repeat, event.modifiers);
        case input::Kind.KEY_UP: return self.key(event.key, false, false, event.modifiers);
        case input::Kind.FOCUS_IN: self.window_focus(true)!;
        case input::Kind.FOCUS_OUT: self.window_focus(false)!;
        case input::Kind.RESIZE: self.invalidate_layout()!;
        case input::Kind.MODIFIERS_CHANGED: case input::Kind.MODIFIERS_SYNC: case input::Kind.PREFERENCES_CHANGED: return (ui::Action)0;
        case input::Kind.TEXT: return (ui::Action)0; // Editing belongs to the focused model/controller.
        case input::Kind.TEXT_BOUNDARY:
            retire_chords(state); state.key_arm = {}; self.app.invalidate()!; return (ui::Action)0;
        case input::Kind.COMPOSITION_START: case input::Kind.COMPOSITION_UPDATE:
        case input::Kind.COMPOSITION_COMMIT: case input::Kind.COMPOSITION_END:
            self.app.invalidate()!; return (ui::Action)0;
        default: return input::INVALID_EVENT~;
    }
    return (ui::Action)0;
}
