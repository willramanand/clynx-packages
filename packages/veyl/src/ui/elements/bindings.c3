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
    bindings::Sequence keys;
    ulong input_generation;
    uint paired_mask;
    bool named;
    uint candidate_index;
    bindings::Evidence evidence;
    ulong named_generation, map_generation;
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
    if (input::extended_text_key(stroke.key)) return true;
    bool letter = stroke.key == input::Key.A || stroke.key == input::Key.Z || stroke.key == input::Key.Y || stroke.key == input::Key.C ||
        stroke.key == input::Key.V || stroke.key == input::Key.X || (stroke.key >= input::Key.B && stroke.key <= input::Key.W);
    bool digit = stroke.key >= input::Key.DIGIT_0 && stroke.key <= input::Key.DIGIT_9;
    if (!letter && !digit && stroke.key != input::Key.SPACE) return false;
    // Legacy exact matching stays conservative. The chord consumer can admit
    // these strokes only with an owned native preview and decision ticket.
    return !letter || !(stroke.modifiers & input::CONTROL) || (bool)(stroke.modifiers & input::ALT);
}
fn KeyMatch? Tree.key_binding(&self, bindings::Keymap* map, input::Event event, bool composing = false)
{
    if (!event.valid()) return input::INVALID_EVENT~;
    State* state = validate_tree(self)!;
    if (state.active) return FRAME_BUSY~;
    if (state.layout_dirty) return STALE_LAYOUT~;
    if (!state.window_active || composing || event.kind != input::Kind.KEY_DOWN || event.key_text.mode == input::KeyTextMode.PREFER_CHARACTER ||
        event.key_text.mode == input::KeyTextMode.REPLAY) return {};
    if (!map) return bindings::INVALID_MAP~;
    ElementId origin = state.focused.slot ? state.focused : state.action_root;
    bindings::Stroke stroke = {event.key, event.modifiers};
    if (text_stroke(stroke)) return {};
    bindings::ContextPath path = self.key_contexts(origin)!;
    bindings::Match matched = map.match(stroke, path.storage[:path.count], event.repeat)!;
    if (!matched.consumed) return {};
    if (state.chords.resolver.buffered.count) retire_chords(state);
    if (state.binding_exhausted || state.issued_generation == ulong::max) return GENERATION_EXHAUSTED~;
    state.issued_generation++; state.issued_map = *map;
    cancel_held(state); self.app.invalidate()!;
    return {.tree = self.identity, .committed_epoch = state.committed_epoch, .map_revision = map.revision,
        .origin = origin, .stroke = stroke, .context = matched.context, .action = matched.action,
        .consumed = true, .repeat = event.repeat, .input_generation = state.binding_generation, .map_generation = state.issued_generation};
}
fn ActionRoute? Tree.binding_route(&self, bindings::Keymap* map, KeyMatch matched, bool composing = false)
{
    return binding_route_impl(self, map, matched, composing, null, false);
}
fn ActionRoute? binding_route_impl(Tree* self, bindings::Keymap* map, KeyMatch matched, bool composing,
    bindings::ContextPath* override_path, bool named, ElementId captured_origin = {}) @private
{
    State* state = validate_tree(self)!;
    if (state.active) return FRAME_BUSY~;
    if (state.layout_dirty) return STALE_LAYOUT~;
    if (!map || !map.valid()) return bindings::INVALID_MAP~;
    if (!matched.consumed || !matched.action || !matched.stroke.valid()) return INVALID_ACTION~;
    if (named && !matched.keys.count) return INVALID_ACTION~;
    if (matched.named != named || !matched.map_generation || matched.map_generation != state.issued_generation || !state.issued_map.same(map)) return STALE_ROUTE~;
    ElementId origin = captured_origin.slot ? captured_origin : (state.focused.slot ? state.focused : state.action_root);
    if (composing || (!matched.keys.count && text_stroke(matched.stroke)) || !state.window_active || matched.tree != self.identity || matched.committed_epoch != state.committed_epoch ||
        matched.map_revision != map.revision || !matched.origin.equals(origin) || state.binding_exhausted ||
        matched.input_generation != state.binding_generation) return STALE_ROUTE~;
    bindings::ContextPath path;
    if (override_path) { path = *override_path; }
    else { path = self.key_contexts(origin)!; }
    bindings::Match current;
    if (matched.keys.count)
    {
        if (!matched.keys.valid()) return INVALID_ACTION~;
        if (matched.paired_mask >> matched.keys.count) return INVALID_ACTION~;
        for (uint i = 0; i < matched.keys.count; i++)
        {
            if (text_stroke(matched.keys.storage[i]) && !(matched.paired_mask & (1u << i))) return STALE_ROUTE~;
        }
        bindings::Keymap eligible = command_map(map)!;
        if (eligible.ordered)
        {
            bindings::Candidates candidates = eligible.candidates(matched.keys, path.storage[:path.count], matched.repeat, &matched.evidence)!;
            if (matched.candidate_index >= candidates.count) return STALE_ROUTE~;
            current = candidates.storage[matched.candidate_index];
        }
        else
        {
            if (matched.candidate_index) return STALE_ROUTE~;
            bindings::Sequence first = matched.keys; first.count = 1;
            bindings::Prefix prefix = eligible.prefix(first, path.storage[:path.count])!;
            if (!prefix.consumed || prefix.context != matched.context) return STALE_ROUTE~;
            current = eligible.prefix_in(matched.keys, matched.context, matched.repeat)!.exact;
        }
    }
    else { current = map.match(matched.stroke, path.storage[:path.count], matched.repeat)!; }
    if (!current.consumed || current.action != matched.action || current.context != matched.context) return STALE_ROUTE~;
    return self.action_route(matched.action, origin);
}
