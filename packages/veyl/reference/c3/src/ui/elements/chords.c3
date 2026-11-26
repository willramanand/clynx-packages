// Original C3 tree integration of the copied sequence resolver. Buffer native-
// independent key packets, not only strokes: failed prefixes replay releases and
// repeats in order. A fresh event is retried only after those effects run.
// Pinned GPUI keymap.rs/window.rs behavior references: docs/port-map.md.
module ui::elements;
import input, input::bindings, ui, gpui @public;
const CHORD_PACKETS = input::CAPACITY;
alias ChordRetire @private=fn void(void* context);
enum ChordKind { COMMAND, INPUT }
struct ChordKey
{
    input::Kind kind;
    input::Key key;
    input::Modifiers modifiers;
    bool repeat;
    input::KeyText text;
}
fn input::Event ChordKey.event(self)
{
    input::KeyText text = self.text;
    if (self.kind == input::Kind.KEY_DOWN) text.mode = input::KeyTextMode.REPLAY;
    return {.kind = self.kind, .key = self.key, .modifiers = self.modifiers, .repeat = self.repeat, .key_text = text};
}
struct ChordItem { ChordKind kind; KeyMatch command; ChordKey key;uint fallback_start,fallback_count;bool has_fallback;uint command_group;bool conditional_replay; }
struct ChordResult
{
    ChordItem[CHORD_PACKETS + bindings::SEQUENCE_LIMIT + 1] storage;
    uint count;
    bool consumed, retry, pending, cancelled;
    // Command delivery may find no handler in any candidate. Preserve
    // its original input for ordinary replay without a second native translation.
    ChordKey[CHORD_PACKETS + 1] unhandled_input;
    uint unhandled_count;
    input::Key recognized_modifier;
    input::Event retry_input;
    bool has_retry_input;
}
struct BufferedKey @private { ChordKey key; uint stroke_index;bool replay;uint retired_group; }
struct ChordState @private
{
    bindings::Resolver resolver;
    BufferedKey[CHORD_PACKETS] packets;
    uint count;
    uint paired_mask;
    bool[bindings::SEQUENCE_LIMIT] released;
    ElementId origin;
    bool named;
    bindings::ScopePath named_scopes;
    bindings::NamedKeymap named_map;
}
fn void clear_chord_packets(ChordState* chords) @private
{
    chords.count = 0; chords.paired_mask = 0; chords.released = {}; chords.origin = {};
    chords.named = false; chords.named_scopes.count = 0;
    chords.named_map.count = 0; chords.named_map.revision = 0;
}
fn void retire_chords(State* state) @private
{
    if(state.chord_retire)state.chord_retire(state.chord_retire_context);
    gpui::cancel_pending_input(state.pending_input_source);
    clear_timeout_owner(state);
    state.modifiers.cancel();
    (void)state.chords.resolver.cancel(); clear_chord_packets(&state.chords);
    // Latch exhaustion instead of wrapping an old delivery token back to life.
    if (state.binding_generation == ulong::max) { state.binding_exhausted = true; }
    else { state.binding_generation++; }
}
fn bool chord_context_retained(State* state) @private
{
    if (!state.chords.resolver.buffered.count) return true;
    ElementId origin = state.focused.slot ? state.focused : state.action_root;
    if (!origin.equals(state.chords.origin) || !origin.slot || origin.slot > state.slot_capacity) return false;
    Path* target = &state.slot_paths[origin.slot - 1];
    if (state.chords.named)
    {
        bindings::ScopePath* current = mem::new(bindings::ScopePath); defer mem::free(current);
        if (catch err = collect_scopes(state, target, current)) return false;
        return state.chords.named_scopes.same(current);
    }
    bindings::ContextPath saved = state.chords.resolver.contexts;
    uint count = 0;
    for (uint depth = 1; depth <= target.depth; depth++)
    {
        foreach (node : state.actions[:state.action_count])
        {
            Path* path = &state.slot_paths[node.id.slot - 1];
            if (!node.context || path.depth != depth || !ancestor(path, target)) continue;
            if (count >= saved.count || saved.storage[count++] != node.context) return false;
        }
    }
    return count == saved.count;
}
fn bindings::Keymap? command_map(bindings::Keymap* map) @private
{
    if (!map || !map.valid()) return bindings::INVALID_MAP~;
    // Eligibility is checked per actual event. Future strokes in a sequence may
    // have text, but no printable stroke can advance without native preview proof.
    return *map;
}
fn KeyMatch chord_match(Tree* tree, State* state, bindings::Keymap* map, ElementId origin, bindings::Command command, uint paired) @private =>
    {.tree = tree.identity, .committed_epoch = state.committed_epoch, .map_revision = map.revision, .origin = origin,
     .stroke = command.keys.storage[0], .context = command.context, .action = command.action, .consumed = true,
     .repeat = command.repeat, .keys = command.keys, .input_generation = state.binding_generation,
     .paired_mask = paired & ((1u << command.keys.count) - 1), .evidence = command.evidence};
fn void resolved_packets(ChordResult* result, Tree* tree, State* state, bindings::Keymap* map, ChordState* prior, bindings::Resolution resolved) @private
{
    result.pending = resolved.pending; result.cancelled = resolved.cancelled;
    if (resolved.cancelled) return;
    if(has_replay_packets(prior))
    {RematchGroups groups;append_rematch_delivery(&groups,&resolved);rematch_packets(result,tree,state,map,prior,&groups);return;}
    uint first = 0;
    foreach (delivery : resolved.storage[:resolved.count])
    {
        if (delivery.kind != bindings::DeliveryKind.COMMAND) continue;
        result.storage[result.count++] = {.kind = ChordKind.COMMAND, .command = chord_match(tree, state, map, prior.origin, delivery.command, prior.paired_mask)};
        first = delivery.command.keys.count;
    }
    foreach (packet : prior.packets[:prior.count])
    {
        if (packet.stroke_index >= first) { result.storage[result.count++] = {.kind = ChordKind.INPUT, .key = packet.key}; }
        else { result.unhandled_input[result.unhandled_count++] = packet.key; }
    }
}
fn void? append_key(ChordState* chords, input::Event event, uint index) @private
{
    if (chords.count == CHORD_PACKETS) return input::OVERFLOW~;
    chords.packets[chords.count++] = {.key={event.kind, event.key, event.modifiers, event.repeat, event.key_text}, .stroke_index=index};
}
fn bool buffered_literal(ChordState* chords) @private
{
    foreach (packet : chords.packets[:chords.count]) { if (packet.key.text.length) return true; }
    return false;
}
fn bool text_intent(input::Event event) @private =>
    event.kind == input::Kind.TEXT || event.kind == input::Kind.TEXT_BOUNDARY || event.kind == input::Kind.COMPOSITION_START ||
    event.key_text.mode == input::KeyTextMode.PREFER_CHARACTER;
fn bool cancellation_event(input::Kind kind) @private =>
    kind == input::Kind.PRESS || kind == input::Kind.CANCEL || kind == input::Kind.RESIZE || kind == input::Kind.FOCUS_OUT || kind == input::Kind.FOCUS_IN ||
    kind == input::Kind.WHEEL || kind == input::Kind.WHEEL_HORIZONTAL || kind == input::Kind.KEYBOARD_LAYOUT || kind == input::Kind.COMPOSITION_UPDATE || kind == input::Kind.COMPOSITION_COMMIT || kind == input::Kind.COMPOSITION_END;
fn State*? chord_tree(Tree* tree, ulong now,bool query=false) @private
{
    State* state = validate_tree(tree)!;
    if(!query && (listener_tree_busy(tree) || (state.key_consumer && !state.key_consumer_access)))return FRAME_BUSY~;
    if (state.active) return FRAME_BUSY~;
    if (state.layout_dirty) return STALE_LAYOUT~;
    if (state.binding_exhausted || state.issued_generation == ulong::max) return GENERATION_EXHAUSTED~;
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
    State* state = chord_tree(self, now,true)!;
    reconcile_timeout_owner(state, now)!;
    return state.chords.resolver.wait_ms(now);
}
// Caller owns output storage. Heap staging avoids large value-return stack
// amplification and leaves both output and pending packets intact on failure.
fn void? publish_chord(State* state, ChordState* candidate, ChordResult* result, ChordResult* output, bindings::Keymap* map, ulong now) @private
{
    gpui::PendingInputPlan plan=gpui::prepare_pending_change(state.pending_input_source,&state.chords.resolver,&candidate.resolver,now)!;
    defer gpui::cancel_pending_plan(&plan);
    bool issued = false;
    foreach (&item : result.storage[:result.count])
    {
        if (item.kind != ChordKind.COMMAND) continue;
        if (!issued) { state.issued_generation++; state.issued_map = *map; issued = true; }
        item.command.map_generation = state.issued_generation;
    }
    state.chords = *candidate;
    if (!state.chords.resolver.paused) clear_timeout_owner(state);
    *output = *result;
    gpui::publish_pending_change(&plan);
}
fn void? finish_before(ChordResult* result, Tree* tree, State* state, bindings::Keymap* map, ChordState* candidate,
    bindings::ContextPath path, ulong now) @private
{
    bindings::Resolution finished = candidate.resolver.finish(map, path.storage[:path.count], now)!;
    resolved_packets(result, tree, state, map, candidate, finished);
    clear_chord_packets(candidate); result.consumed = true; result.retry = true;
}
fn void? Tree.expire_chords(&self, bindings::Keymap* map, ulong now, ChordResult* output, bool composing = false)
{
    expire_chords_impl(self, map, now, output, composing, null, null, null)!;
}
fn bool change_domain(ChordState* candidate, bindings::NamedKeymap* named_source) @private
{
    if (!candidate.resolver.buffered.count) return false;
    if (candidate.named == (named_source != null) && (!named_source || candidate.named_map.same(named_source))) return false;
    (void)candidate.resolver.cancel(); clear_chord_packets(candidate); return true;
}
fn void? expire_chords_impl(Tree* self, bindings::Keymap* map, ulong now, ChordResult* output, bool composing,
    bindings::ContextPath* override_path, bindings::ScopePath* named_scopes, bindings::NamedKeymap* named_source) @private
{
    if (!output) return input::INVALID_EVENT~;
    State* state = chord_tree(self, now)!;
    bindings::Keymap eligible = command_map(map)!;
    ChordResult* result = mem::new(ChordResult); defer mem::free(result);
    if (composing || !state.window_active)
    {
        retire_chords(state); result.cancelled = true; *output = *result; return;
    }
    ChordState* candidate = mem::new(ChordState); defer mem::free(candidate);
    *candidate = state.chords;
    (void)refresh_paused_resolver(state, &candidate.resolver, now)!;
    bool domain_changed = change_domain(candidate, named_source);
    ElementId origin = state.focused.slot ? state.focused : state.action_root;
    bindings::ContextPath path;
    if (override_path) { path = *override_path; }
    else { path = self.key_contexts(origin)!; }
    bindings::Resolution resolved = candidate.resolver.expire(&eligible, path.storage[:path.count], now)!;
    if (!resolved.pending) { resolved_packets(result, self, state, map, candidate, resolved); clear_chord_packets(candidate); }
    else { result.pending = true; }
    result.cancelled = result.cancelled || domain_changed;
    publish_chord(state, candidate, result, output, map, now)!;
}
fn void? Tree.key_chords(&self, bindings::Keymap* map, input::Event event, ulong now, ChordResult* output, bool composing = false, bool consume_modifier = false)
{
    key_chords_impl(self, map, event, now, output, composing, null, null, null, consume_modifier)!;
}
fn void? key_chords_step(Tree* self, bindings::Keymap* map, input::Event event, ulong now, ChordResult* output, bool composing,
    bindings::ContextPath* override_path, bindings::ScopePath* named_scopes, bindings::NamedKeymap* named_source, ElementId captured_origin = {}) @private
{
    if (!output || !event.valid()) return input::INVALID_EVENT~;
    State* state = chord_tree(self, now)!;
    bindings::Keymap eligible = command_map(map)!;
    ChordResult* result = mem::new(ChordResult); defer mem::free(result);
    if (event.key_text.mode == input::KeyTextMode.REPLAY) { *output = *result; return; }
    if (composing || !state.window_active || cancellation_event(event.kind) || (text_intent(event) && !buffered_literal(&state.chords)))
    {
        retire_chords(state); result.cancelled = true; *output = *result; return;
    }
    ChordState* candidate = mem::new(ChordState); defer mem::free(candidate);
    *candidate = state.chords;
    (void)refresh_paused_resolver(state, &candidate.resolver, now)!;
    bool domain_changed = change_domain(candidate, named_source);
    ElementId origin = captured_origin.slot ? captured_origin : (state.focused.slot ? state.focused : state.action_root);
    bindings::ContextPath path;
    if (override_path) { path = *override_path; }
    else { path = self.key_contexts(origin)!; }
    bool waiting = candidate.resolver.buffered.count != 0;
    bindings::Resolution elapsed = candidate.resolver.expire(&eligible, path.storage[:path.count], now)!;
    if (elapsed.cancelled) clear_chord_packets(candidate);
    if (!elapsed.pending && waiting && !elapsed.cancelled)
    {
        resolved_packets(result, self, state, map, candidate, elapsed);
        clear_chord_packets(candidate); result.consumed = true; result.retry = true;
        publish_chord(state, candidate, result, output, map, now)!; return;
    }
    bool pending = candidate.resolver.buffered.count != 0;
    if (text_intent(event))
    {
        if (pending)
        {
            finish_before(result, self, state, &eligible, candidate, path, now)!;
            publish_chord(state, candidate, result, output, map, now)!;
        }
        else
        {
            state.chords = *candidate; retire_chords(state);
            result.cancelled = true; *output = *result;
        }
        return;
    }
    if (event.kind == input::Kind.KEY_UP && pending)
    {
        for (uint i = 0; i < candidate.resolver.buffered.count; i++)
        {
            if (candidate.resolver.buffered.storage[i].key != event.key || candidate.released[i]) continue;
            append_key(candidate, event, i)!;
            candidate.released[i] = true; result.consumed = true; result.pending = true;
            publish_chord(state, candidate, result, output, map, now)!; return;
        }
    }
    if (event.kind != input::Kind.KEY_DOWN)
    {
        result.pending = pending; result.cancelled = elapsed.cancelled || domain_changed;
        publish_chord(state, candidate, result, output, map, now)!; return;
    }
    bindings::Stroke stroke = {event.key, event.modifiers};
    bool paired = event.key_text.mode == input::KeyTextMode.PREVIEW && event.key_ticket.present();
    bool permitted = !text_stroke(stroke) || paired;
    if (!pending && !permitted)
    {
        result.cancelled = elapsed.cancelled || domain_changed; publish_chord(state, candidate, result, output, map, now)!; return;
    }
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
            extends = permitted && repeat_index < bindings::SEQUENCE_LIMIT;
        }
        else
        {
            bindings::Sequence next = candidate.resolver.buffered;
            next.storage[next.count++] = stroke;
            bindings::Evidence next_evidence = candidate.resolver.evidence; next_evidence.append(event)!;
            bindings::Prefix prefix;
            if (eligible.ordered) { prefix = eligible.prefix(next, path.storage[:path.count], false, &next_evidence)!; }
            else { prefix = eligible.prefix_in(next, candidate.resolver.scope, false, &next_evidence)!; }
            extends = permitted && prefix.consumed;
        }
        if (!extends)
        {
            finish_before(result, self, state, &eligible, candidate, path, now)!;
            publish_chord(state, candidate, result, output, map, now)!; return;
        }
    }
    uint paired_mask = candidate.paired_mask;
    if (paired && (!event.repeat || !pending)) paired_mask |= 1u << candidate.resolver.buffered.count;
    uint previous_count=candidate.resolver.buffered.count;
    bindings::Resolution resolved = candidate.resolver.step_event(&eligible, event, path.storage[:path.count], now, self.edit_action()! != (ui::Action)0 || self.has_input_handler()!)!;
    result.pending = resolved.pending; result.cancelled = elapsed.cancelled || domain_changed; result.consumed = true;
    if (resolved.count && resolved.storage[0].kind == bindings::DeliveryKind.REPLAY) result.consumed = false;
    if (resolved.pending)
    {
        append_key(candidate, event, event.repeat ? repeat_index : candidate.resolver.buffered.count - 1)!;
        candidate.origin = origin; candidate.paired_mask = paired_mask;
        candidate.named = named_scopes != null;
        if (named_scopes) candidate.named_scopes = *named_scopes;
        if (named_source) candidate.named_map = *named_source;
    }
    else if(has_replay_packets(candidate))
    {
        append_key(candidate,event,previous_count)!;candidate.origin=origin;candidate.paired_mask=paired_mask;
        RematchGroups groups;append_rematch_delivery(&groups,&resolved);rematch_packets(result,self,state,map,candidate,&groups);clear_chord_packets(candidate);
    }
    else
    {
        foreach (delivery : resolved.storage[:resolved.count])
        {
            if (delivery.kind == bindings::DeliveryKind.COMMAND)
            {
                result.storage[result.count++] = {.kind = ChordKind.COMMAND, .command = chord_match(self, state, map, origin, delivery.command, paired_mask)};
                // The scoped consumer must also replay numeric commands whose
                // real action route contains no accepting handler.
                {
                    foreach (packet : candidate.packets[:candidate.count])
                    {
                        if (packet.stroke_index < delivery.command.keys.count) result.unhandled_input[result.unhandled_count++] = packet.key;
                    }
                    result.unhandled_input[result.unhandled_count++] = {event.kind, event.key, event.modifiers, event.repeat, event.key_text};
                }
            }
        }
        clear_chord_packets(candidate);
    }
    publish_chord(state, candidate, result, output, map, now)!;
    if (result.consumed) { cancel_held(state); self.app.invalidate()!; }
}

fn bindings::PendingStatus? Tree.chord_status(&self, ulong now)
{
    State* state = chord_tree(self, now,true)!;
    reconcile_timeout_owner(state, now)!;
    return state.chords.resolver.status(now);
}
fn void? Tree.pending_input(&self, ulong now, bindings::PendingInputSnapshot* output)
{
    if (!output) return bindings::INVALID_RESOLVER~;
    State* state = chord_tree(self, now,true)!;
    bindings::Resolver* stage = mem::new(bindings::Resolver); defer mem::free(stage);
    *stage = state.chords.resolver;
    bool resumed = refresh_paused_resolver(state, stage, now)!;
    gpui::PendingInputPlan plan;
    if(resumed)plan=gpui::prepare_pending_change(state.pending_input_source,&state.chords.resolver,stage,now)!;
    defer gpui::cancel_pending_plan(&plan);
    stage.pending_input(now, output)!;
    if (resumed) state.chords.resolver = *stage;
    if (!state.chords.resolver.paused) clear_timeout_owner(state);
    gpui::publish_pending_change(&plan);
}
