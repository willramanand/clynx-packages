// Modifier changes are not key presses. A recognized clean release is passed
// through the normal keymap only once; retries explicitly own its copied event.
module ui::elements;
import input, input::bindings;
fn input::ModifierState? Tree.modifier_state(&self)
{
    State* state = validate_tree(self)!;
    if (state.active) return FRAME_BUSY~;
    return state.modifiers;
}
fn void? key_chords_impl(Tree* self, bindings::Keymap* map, input::Event event, ulong now, ChordResult* output, bool composing,
    bindings::ContextPath* path, bindings::ScopePath* scopes, bindings::NamedKeymap* source, bool consume_modifier = false, ElementId captured_origin = {}) @private
{
    if (!output || !event.valid()) return input::INVALID_EVENT~;
    State* state = chord_tree(self, now)!;
    input::ModifierState next = state.modifiers;
    input::Key recognized = next.update(event)!;
    if (composing || !state.window_active) { next.cancel(); recognized = input::Key.NONE; }
    input::Event translated = event;
    if (recognized != input::Key.NONE && !consume_modifier) translated = {.kind = input::Kind.KEY_DOWN, .key = recognized};
    key_chords_step(self, map, translated, now, output, composing, path, scopes, source, captured_origin)!;
    state.modifiers = next;
    output.recognized_modifier = recognized;
    if (recognized != input::Key.NONE && consume_modifier) output.consumed = true;
    if (recognized != input::Key.NONE && !consume_modifier && output.retry)
    {
        output.retry_input = translated; output.has_retry_input = true;
    }
}
