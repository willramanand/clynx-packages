module ui::elements;
import input, input::bindings, ui;
struct KeyMatch
{
    ulong tree, committed_epoch, map_revision;
    ElementId origin;
    bindings::Stroke stroke;
    bindings::Context context;
    ui::Action action;
    bool consumed, repeat;
}
fn Element Element.key_context(self, bindings::Context context) { self.context_tag = context; return self; }
fn bindings::ContextPath? Tree.key_contexts(&self, ElementId target)
{
    State* state = validate_tree(self)!;
    if (state.active) return FRAME_BUSY~;
    if (state.layout_dirty) return STALE_LAYOUT~;
    Slot* origin = resolve(self, target)!;
    bindings::ContextPath result;
    for (uint depth = 1; depth <= origin.path.depth; depth++)
    {
        foreach (node : state.actions[:state.action_count])
        {
            if (!node.context) continue;
            Path path = state.slots[node.id.slot - 1].path;
            if (path.depth != depth || !ancestor(path, origin.path)) continue;
            if (result.count == bindings::CONTEXT_LIMIT) return CAPACITY~;
            result.storage[result.count++] = node.context;
        }
    }
    return result;
}
fn bool text_stroke(bindings::Stroke stroke) @private
{
    bool letter = stroke.key == input::Key.A || stroke.key == input::Key.Z || stroke.key == input::Key.Y || stroke.key == input::Key.C ||
        stroke.key == input::Key.V || stroke.key == input::Key.X || (stroke.key >= input::Key.B && stroke.key <= input::Key.W);
    bool digit = stroke.key >= input::Key.DIGIT_0 && stroke.key <= input::Key.DIGIT_9;
    if (!letter && !digit && stroke.key != input::Key.SPACE) return false;
    // Ctrl+Latin letters produce control characters, not ordinary text. Other
    // printable strokes (including AltGr) stay with text entry until the native
    // adapter supplies reliable key/text correlation and suppression.
    return !letter || !(stroke.modifiers & input::CONTROL) || (bool)(stroke.modifiers & input::ALT);
}
fn KeyMatch? Tree.key_binding(&self, bindings::Keymap* map, input::Event event, bool composing = false)
{
    if (!event.valid()) return input::INVALID_EVENT~;
    State* state = validate_tree(self)!;
    if (state.active) return FRAME_BUSY~;
    if (state.layout_dirty) return STALE_LAYOUT~;
    if (!state.window_active || composing || event.kind != input::Kind.KEY_DOWN) return {};
    if (!map) return bindings::INVALID_MAP~;
    ElementId origin = state.focused.slot ? state.focused : state.action_root;
    bindings::Stroke stroke = {event.key, event.modifiers};
    if (text_stroke(stroke)) return {};
    bindings::ContextPath path = self.key_contexts(origin)!;
    bindings::Match matched = map.match(stroke, path.storage[:path.count], event.repeat)!;
    if (!matched.consumed) return {};
    cancel_held(state); self.app.invalidate()!;
    return {self.identity, state.committed_epoch, map.revision, origin, stroke, matched.context, matched.action, true, event.repeat};
}
fn ActionRoute? Tree.binding_route(&self, bindings::Keymap* map, KeyMatch matched, bool composing = false)
{
    State* state = validate_tree(self)!;
    if (state.active) return FRAME_BUSY~;
    if (state.layout_dirty) return STALE_LAYOUT~;
    if (!map || !map.valid()) return bindings::INVALID_MAP~;
    if (!matched.consumed || !matched.action || !matched.stroke.valid()) return INVALID_ACTION~;
    ElementId origin = state.focused.slot ? state.focused : state.action_root;
    if (composing || text_stroke(matched.stroke) || !state.window_active || matched.tree != self.identity || matched.committed_epoch != state.committed_epoch ||
        matched.map_revision != map.revision || !matched.origin.equals(origin)) return STALE_ROUTE~;
    bindings::ContextPath path = self.key_contexts(origin)!;
    bindings::Match current = map.match(matched.stroke, path.storage[:path.count], matched.repeat)!;
    if (!current.consumed || current.action != matched.action || current.context != matched.context) return STALE_ROUTE~;
    return self.action_route(matched.action, origin);
}
