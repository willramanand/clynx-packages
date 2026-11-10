// Original C3 tree integration of the copied sequence resolver. Buffer native-
// independent key packets, not only strokes: failed prefixes replay releases and
// repeats in order. A fresh event is retried only after those effects run.
// Pinned GPUI keymap.rs/window.rs behavior references: docs/port-map.md.
module ui::elements;
import input, input::bindings, ui;
const CHORD_PACKETS = input::CAPACITY;
enum ChordKind { COMMAND, INPUT }
struct ChordKey
{
    input::Kind kind;
    input::Key key;
    input::Modifiers modifiers;
    bool repeat;
}
fn input::Event ChordKey.event(self) => {.kind = self.kind, .key = self.key, .modifiers = self.modifiers, .repeat = self.repeat};
struct ChordItem { ChordKind kind; KeyMatch command; ChordKey key; }
struct ChordResult
{
    ChordItem[CHORD_PACKETS + 1] storage;
    uint count;
    bool consumed, retry, pending, cancelled;
}
struct BufferedKey @private { ChordKey key; uint stroke_index; }
struct ChordState @private
{
    bindings::Resolver resolver;
    BufferedKey[CHORD_PACKETS] packets;
    uint count;
    bool[bindings::SEQUENCE_LIMIT] released;
    ElementId origin;
}
fn void clear_chord_packets(ChordState* chords) @private
{
    chords.count = 0; chords.released = {}; chords.origin = {};
}
fn void retire_chords(State* state) @private
{
    (void)state.chords.resolver.cancel(); clear_chord_packets(&state.chords);
    // Latch exhaustion instead of wrapping an old delivery token back to life.
    if (state.binding_generation == ulong::max) { state.binding_exhausted = true; }
    else { state.binding_generation++; }
}
fn bool chord_context_retained(State* state) @private
{
    if (!state.chords.resolver.buffered.count) return true;
    ElementId origin = state.focused.slot ? state.focused : state.action_root;
    if (!origin.equals(state.chords.origin) || !origin.slot || origin.slot > LIMIT) return false;
    Path target = state.slots[origin.slot - 1].path;
    bindings::ContextPath saved = state.chords.resolver.contexts;
    uint count = 0;
    for (uint depth = 1; depth <= target.depth; depth++)
    {
        foreach (node : state.actions[:state.action_count])
        {
            Path path = state.slots[node.id.slot - 1].path;
            if (!node.context || path.depth != depth || !ancestor(path, target)) continue;
            if (count >= saved.count || saved.storage[count++] != node.context) return false;
        }
    }
    return count == saved.count;
}
fn bindings::Keymap? command_map(bindings::Keymap* map) @private
{
    if (!map || !map.valid()) return bindings::INVALID_MAP~;
    bindings::Keymap result = {.revision = map.revision};
    foreach (binding : map.entries[:map.count])
    {
        bool eligible = true;
        foreach (stroke : binding.sequence.storage[:binding.sequence.count])
        {
            if (text_stroke(stroke)) { eligible = false; break; }
        }
        if (eligible) result.entries[result.count++] = binding;
    }
    return result;
}
fn KeyMatch chord_match(Tree* tree, State* state, bindings::Keymap* map, ElementId origin, bindings::Command command) @private =>
    {.tree = tree.identity, .committed_epoch = state.committed_epoch, .map_revision = map.revision, .origin = origin,
     .stroke = command.keys.storage[0], .context = command.context, .action = command.action, .consumed = true,
     .repeat = command.repeat, .keys = command.keys, .input_generation = state.binding_generation};
fn ChordResult resolved_packets(Tree* tree, State* state, bindings::Keymap* map, ChordState prior, bindings::Resolution resolved) @private
{
    ChordResult result = {.pending = resolved.pending, .cancelled = resolved.cancelled};
    if (resolved.cancelled) return result;
    uint first = 0;
    foreach (delivery : resolved.storage[:resolved.count])
    {
        if (delivery.kind != bindings::DeliveryKind.COMMAND) continue;
        result.storage[result.count++] = {.kind = ChordKind.COMMAND, .command = chord_match(tree, state, map, prior.origin, delivery.command)};
        first = delivery.command.keys.count;
    }
    foreach (packet : prior.packets[:prior.count])
    {
        if (packet.stroke_index >= first) result.storage[result.count++] = {.kind = ChordKind.INPUT, .key = packet.key};
    }
    return result;
}
fn void? append_key(ChordState* chords, input::Event event, uint index) @private
{
    if (chords.count == CHORD_PACKETS) return input::OVERFLOW~;
    chords.packets[chords.count++] = {{event.kind, event.key, event.modifiers, event.repeat}, index};
}
fn bool cancellation_event(input::Kind kind) @private =>
    kind == input::Kind.PRESS || kind == input::Kind.CANCEL || kind == input::Kind.RESIZE || kind == input::Kind.FOCUS_OUT || kind == input::Kind.FOCUS_IN ||
    kind == input::Kind.WHEEL || kind == input::Kind.COMPOSITION_START || kind == input::Kind.COMPOSITION_UPDATE ||
    kind == input::Kind.COMPOSITION_COMMIT || kind == input::Kind.COMPOSITION_END || kind == input::Kind.TEXT || kind == input::Kind.TEXT_BOUNDARY;
fn State*? chord_tree(Tree* tree, ulong now) @private
{
    State* state = validate_tree(tree)!;
    if (state.active) return FRAME_BUSY~;
    if (state.layout_dirty) return STALE_LAYOUT~;
    if (state.binding_exhausted) return GENERATION_EXHAUSTED~;
    if (state.chords.resolver.clock_started && now < state.chords.resolver.last_time) return bindings::INVALID_CLOCK~;
    return state;
}
fn bool? Tree.cancel_chords(&self)
{
    State* state = validate_tree(self)!;
    if (state.active) return FRAME_BUSY~;
    bool pending = state.chords.resolver.buffered.count != 0;
    retire_chords(state); return pending;
}
fn uint? Tree.chord_wait(&self, ulong now)
{
    State* state = chord_tree(self, now)!;
    return state.chords.resolver.wait_ms(now);
}
fn ChordResult? Tree.expire_chords(&self, bindings::Keymap* map, ulong now, bool composing = false)
{
    State* state = chord_tree(self, now)!;
    bindings::Keymap eligible = command_map(map)!;
    if (composing || !state.window_active)
    {
        retire_chords(state); return {.cancelled = true};
    }
    ChordState candidate = state.chords;
    ElementId origin = state.focused.slot ? state.focused : state.action_root;
    bindings::ContextPath path = self.key_contexts(origin)!;
    bindings::Resolution resolved = candidate.resolver.expire(&eligible, path.storage[:path.count], now)!;
    ChordResult result;
    if (!resolved.pending) { result = resolved_packets(self, state, map, state.chords, resolved); clear_chord_packets(&candidate); }
    else { result.pending = true; }
    state.chords = candidate;
    return result;
}
fn ChordResult? Tree.key_chords(&self, bindings::Keymap* map, input::Event event, ulong now, bool composing = false)
{
    if (!event.valid()) return input::INVALID_EVENT~;
    State* state = chord_tree(self, now)!;
    bindings::Keymap eligible = command_map(map)!;
    if (composing || !state.window_active || cancellation_event(event.kind) || event.key_text.mode == input::KeyTextMode.PREFER_CHARACTER)
    {
        retire_chords(state); return {.cancelled = true};
    }
    ChordState candidate = state.chords;
    ElementId origin = state.focused.slot ? state.focused : state.action_root;
    bindings::ContextPath path = self.key_contexts(origin)!;
    bindings::Resolution elapsed = candidate.resolver.expire(&eligible, path.storage[:path.count], now)!;
    if (elapsed.cancelled) clear_chord_packets(&candidate);
    if (!elapsed.pending && state.chords.resolver.buffered.count && !elapsed.cancelled)
    {
        ChordResult result = resolved_packets(self, state, map, state.chords, elapsed);
        clear_chord_packets(&candidate); state.chords = candidate;
        result.consumed = true; result.retry = true; return result;
    }
    bool pending = candidate.resolver.buffered.count != 0;
    if (event.kind == input::Kind.KEY_UP && pending)
    {
        for (uint i = 0; i < candidate.resolver.buffered.count; i++)
        {
            if (candidate.resolver.buffered.storage[i].key != event.key || candidate.released[i]) continue;
            append_key(&candidate, event, i)!;
            candidate.released[i] = true; state.chords = candidate;
            return {.consumed = true, .pending = true};
        }
    }
    if (event.kind != input::Kind.KEY_DOWN)
    {
        state.chords = candidate; return {.pending = pending, .cancelled = elapsed.cancelled};
    }
    bindings::Stroke stroke = {event.key, event.modifiers};
    uint repeat_index = bindings::SEQUENCE_LIMIT;
    bool extends = !pending;
    if (pending)
    {
        if (event.repeat)
        {
            for (uint i = 0; i < candidate.resolver.buffered.count; i++)
            {
                if (!candidate.released[i] && candidate.resolver.buffered.storage[i].equals(stroke)) repeat_index = i;
            }
            extends = repeat_index < bindings::SEQUENCE_LIMIT;
        }
        else
        {
            bindings::Sequence next = candidate.resolver.buffered;
            next.storage[next.count++] = stroke;
            extends = eligible.prefix_in(next, candidate.resolver.scope)!.consumed;
        }
        if (!extends)
        {
            ChordState prior = candidate;
            bindings::Resolution finished = candidate.resolver.finish(&eligible, path.storage[:path.count], now)!;
            ChordResult result = resolved_packets(self, state, map, prior, finished);
            clear_chord_packets(&candidate); state.chords = candidate;
            result.consumed = true; result.retry = true; return result;
        }
    }
    bindings::Resolution resolved = candidate.resolver.step(&eligible, stroke, path.storage[:path.count], now, event.repeat)!;
    ChordResult result = {.pending = resolved.pending, .cancelled = elapsed.cancelled, .consumed = true};
    if (resolved.count && resolved.storage[0].kind == bindings::DeliveryKind.REPLAY) result.consumed = false;
    if (resolved.pending)
    {
        append_key(&candidate, event, event.repeat ? repeat_index : candidate.resolver.buffered.count - 1)!;
        candidate.origin = origin;
    }
    else
    {
        foreach (delivery : resolved.storage[:resolved.count])
        {
            if (delivery.kind == bindings::DeliveryKind.COMMAND)
            {
                result.storage[result.count++] = {.kind = ChordKind.COMMAND, .command = chord_match(self, state, map, origin, delivery.command)};
            }
        }
        clear_chord_packets(&candidate);
    }
    if (result.consumed) { cancel_held(state); self.app.invalidate()!; }
    state.chords = candidate; return result;
}
