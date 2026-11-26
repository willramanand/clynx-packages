// Original bounded C3 key-sequence resolver. GPUI reference:
// Zed f0d896f2c18a543335eb155f729d36b624695591, crates/gpui/src/keymap.rs.
// Explicit clocks, copied snapshots and ordered replay are this API's contracts;
// no Rust implementation text, native text packets or callback state is copied.
module input::bindings;
import gpui::action;
excuse { INVALID_RESOLVER, INVALID_CLOCK, DEADLINE_EXHAUSTED }
enum DeliveryKind { COMMAND, REPLAY }
struct Command { Sequence keys; Context context; action::Id action; bool repeat; Evidence evidence; }
struct Delivery { DeliveryKind kind; Command command; Stroke stroke; bool repeat; }
struct Resolution
{
    Delivery[SEQUENCE_LIMIT + 2] storage;
    uint count;
    bool pending, cancelled;
}
struct Resolver
{
    uint timeout_ms;
    ulong last_time, deadline;
    bool clock_started, deadline_active, paused;
    uint paused_remaining_ms;
    Sequence buffered;
    Evidence evidence;
    Keymap captured;
    ContextPath contexts;
    Context scope;
    Command fallback;
}
fn Resolver? resolver(uint timeout_ms = 1000)
{
    if (!timeout_ms || timeout_ms > 60000) return INVALID_RESOLVER~;
    return {.timeout_ms = timeout_ms};
}
fn bool starts_with(Sequence value, Sequence prefix) @private
{
    if (!value.valid() || !prefix.valid() || value.count < prefix.count) return false;
    for (uint i = 0; i < prefix.count; i++)
    {
        if (!value.storage[i].equals(prefix.storage[i])) return false;
    }
    return true;
}
fn bool Resolver.valid(&self)
{
    if (!self || !self.timeout_ms || self.timeout_ms > 60000 || self.buffered.count > SEQUENCE_LIMIT || self.contexts.count > CONTEXT_LIMIT) return false;
    if (!self.buffered.count) return !self.fallback.action && !self.evidence.count && !self.deadline_active && !self.paused && !self.paused_remaining_ms;
    if (!self.clock_started || !self.buffered.valid() || !self.evidence.valid(self.buffered) || !self.captured.valid() ||
        !valid_contexts(self.contexts.storage[:self.contexts.count])) return false;
    if (self.paused)
    {
        if (!self.deadline_active || self.deadline || self.paused_remaining_ms > self.timeout_ms) return false;
    }
    else if (self.paused_remaining_ms || (self.deadline_active ? self.deadline < self.last_time || self.deadline - self.last_time > self.timeout_ms : self.deadline != 0)) return false;
    bool scope_present = !self.scope;
    foreach (context : self.contexts.storage[:self.contexts.count]) { if (context == self.scope) scope_present = true; }
    if (!scope_present) return false;
    if (!self.deadline_active && (self.captured.timeout_policy == TimeoutPolicy.ALWAYS || self.fallback.action ||
        (self.buffered.count == 1 && self.buffered.storage[0].key >= input::Key.MODIFIER_SHIFT && self.buffered.storage[0].key <= input::Key.MODIFIER_FUNCTION))) return false;
    Prefix prefix = continuation(&self.captured, self.buffered, self.contexts.storage[:self.contexts.count], self.scope, &self.evidence)!!;
    if (!prefix.pending) return false;
    if (self.fallback.action)
    {
        if (self.fallback.repeat || !starts_with(self.buffered, self.fallback.keys) || !self.fallback.evidence.valid(self.fallback.keys) ||
            (!self.captured.ordered && self.fallback.context != self.scope)) return false;
        for (uint i = 0; i < self.fallback.keys.count; i++)
        {
            input::KeyText* a = &self.fallback.evidence.text[i]; input::KeyText* b = &self.evidence.text[i];
            input::KeyTicket x = self.fallback.evidence.tickets[i]; input::KeyTicket y = self.evidence.tickets[i];
            if (a.mode != b.mode || a.value()!! != b.value()!! || x.window != y.window || x.sequence != y.sequence) return false;
        }
        Match exact = continuation(&self.captured, self.fallback.keys, self.contexts.storage[:self.contexts.count], self.scope, &self.fallback.evidence)!!.exact;
        if (exact.action != self.fallback.action || exact.context != self.fallback.context || !exact.consumed) return false;
    }
    return true;
}
fn Prefix? continuation(Keymap* map, Sequence keys, Context[] contexts, Context scope, Evidence* evidence = null) @private
{
    if (map.ordered) return map.prefix(keys, contexts, false, evidence);
    return map.prefix_in(keys, scope, false, evidence);
}
fn bool Resolver.cancel(&self)
{
    bool pending = self.buffered.count != 0;
    self.buffered = {}; self.evidence = {}; self.captured = {}; self.contexts = {}; self.scope = (Context)0;
    self.deadline = 0; self.deadline_active = false; self.paused = false; self.paused_remaining_ms = 0; self.fallback = {};
    return pending;
}
fn bool contexts_equal(ContextPath path, Context[] contexts) @private
{
    if (path.count != contexts.len) return false;
    for (uint i = 0; i < path.count; i++) { if (path.storage[i] != contexts[i]) return false; }
    return true;
}
fn void append_command(Resolution* result, Command command) @private
{
    result.storage[result.count++] = {.kind = DeliveryKind.COMMAND, .command = command};
}
fn void append_replay(Resolution* result, Stroke stroke, bool repeat = false) @private
{
    result.storage[result.count++] = {.kind = DeliveryKind.REPLAY, .stroke = stroke, .repeat = repeat};
}
fn void flush(Resolver* self, Resolution* result) @private
{
    uint first = 0;
    if (self.fallback.action)
    {
        append_command(result, self.fallback); first = self.fallback.keys.count;
    }
    for (uint i = first; i < self.buffered.count; i++) append_replay(result, self.buffered.storage[i]);
    (void)self.cancel();
}
fn void? prepare(Resolver* self, Keymap* map, Context[] contexts, ulong now, Resolution* result) @private
{
    if (!self.valid()) return INVALID_RESOLVER~;
    if (!map || !map.valid()) return INVALID_MAP~;
    if (!valid_contexts(contexts)) return INVALID_BINDING~;
    if (self.clock_started && now < self.last_time) return INVALID_CLOCK~;
    if (self.buffered.count && (!self.captured.same(map) || !contexts_equal(self.contexts, contexts)))
    {
        (void)self.cancel(); result.cancelled = true;
    }
    if (self.buffered.count && self.deadline_active && !self.paused && now >= self.deadline) flush(self, result);
    self.last_time = now; self.clock_started = true;
}
fn void? accept(Resolver* self, Keymap* map, Sequence keys, Prefix matched, Context[] contexts, ulong now, bool repeat, Evidence* evidence, bool text_input, Resolution* result) @private
{
    if (!matched.pending || repeat)
    {
        if (matched.exact.action) append_command(result, {.keys = keys, .context = matched.exact.context, .action = matched.exact.action, .repeat = repeat, .evidence = *evidence});
        (void)self.cancel(); return;
    }
    bool standalone = keys.count == 1 && keys.storage[0].key >= input::Key.MODIFIER_SHIFT && keys.storage[0].key <= input::Key.MODIFIER_FUNCTION;
    bool timed = map.timeout_policy == TimeoutPolicy.ALWAYS || self.deadline_active || matched.exact.action || text_input || standalone;
    if (timed && !self.paused && now > ulong::max - self.timeout_ms) return DEADLINE_EXHAUSTED~;
    if (!self.buffered.count)
    {
        self.captured = *map; self.scope = map.ordered ? (Context)0 : matched.context;
        self.contexts = {.count = (uint)contexts.len};
        foreach (index, context : contexts) self.contexts.storage[index] = context;
    }
    self.buffered = keys; self.evidence = *evidence; self.deadline_active = timed;
    self.deadline = timed && !self.paused ? now + self.timeout_ms : 0;
    self.paused_remaining_ms = self.paused ? self.timeout_ms : 0;
    if (matched.exact.action) self.fallback = {.keys = keys, .context = matched.exact.context, .action = matched.exact.action, .evidence = *evidence};
}
// Every returned delivery belongs to the caller: dispatch COMMAND or replay the
// named stroke once, in order. The resolver itself never invokes an application.
fn Resolution? Resolver.step(&self, Keymap* map, Stroke stroke, Context[] contexts, ulong now, bool repeat = false)
{
    return self.step_event(map, {.kind = input::Kind.KEY_DOWN, .key = stroke.key, .modifiers = stroke.modifiers, .repeat = repeat}, contexts, now);
}
fn Resolution? Resolver.step_event(&self, Keymap* map, input::Event event, Context[] contexts, ulong now, bool accepts_text = false)
{
    if (!event.valid() || event.kind != input::Kind.KEY_DOWN || event.key_text.mode == input::KeyTextMode.PREFER_CHARACTER ||
        event.key_text.mode == input::KeyTextMode.REPLAY) return INVALID_BINDING~;
    Stroke stroke = {event.key, event.modifiers}; bool repeat = event.repeat;
    Resolver* candidate = mem::new(Resolver); defer mem::free(candidate); *candidate = *self;
    Resolution result;
    prepare(candidate, map, contexts, now, &result)!;
    if (candidate.buffered.count && repeat)
    {
        // Auto-repeat cannot complete a chord or keep its deadline alive.
        result.pending = true; *self = *candidate; return result;
    }
    if (candidate.buffered.count)
    {
        Sequence extended = candidate.buffered;
        extended.storage[extended.count++] = stroke;
        Evidence extended_evidence = candidate.evidence; extended_evidence.append(event)!;
        Prefix matched = continuation(map, extended, contexts, candidate.scope, &extended_evidence)!;
        if (matched.consumed)
        {
            accept(candidate, map, extended, matched, contexts, now, false, &extended_evidence, accepts_text && event.key_text.mode == input::KeyTextMode.PREVIEW && event.key_text.length != 0, &result)!;
            result.pending = candidate.buffered.count != 0; *self = *candidate; return result;
        }
        // The old prefix resolves first. Only the new stroke is considered as
        // a fresh shortcut; buffered unmatched suffixes replay without rematching.
        flush(candidate, &result);
    }
    Stroke[1] strokes = {stroke};
    Sequence first = sequence(strokes[..])!;
    Evidence first_evidence; first_evidence.append(event)!;
    Prefix matched = map.prefix(first, contexts, repeat, &first_evidence)!;
    if (matched.consumed) { accept(candidate, map, first, matched, contexts, now, repeat, &first_evidence, accepts_text && event.key_text.mode == input::KeyTextMode.PREVIEW && event.key_text.length != 0, &result)!; }
    else { append_replay(&result, stroke, repeat); }
    result.pending = candidate.buffered.count != 0;
    *self = *candidate; return result;
}
fn Resolution? Resolver.expire(&self, Keymap* map, Context[] contexts, ulong now)
{
    Resolver* candidate = mem::new(Resolver); defer mem::free(candidate); *candidate = *self;
    Resolution result;
    prepare(candidate, map, contexts, now, &result)!;
    result.pending = candidate.buffered.count != 0;
    *self = *candidate; return result;
}
// Resolve a mismatched prefix before the caller processes the new input. This
// permits replayed input/actions to change focus before that input is rematched.
fn Resolution? Resolver.finish(&self, Keymap* map, Context[] contexts, ulong now)
{
    Resolver* candidate = mem::new(Resolver); defer mem::free(candidate); *candidate = *self;
    Resolution result;
    prepare(candidate, map, contexts, now, &result)!;
    if (candidate.buffered.count) flush(candidate, &result);
    *self = *candidate; return result;
}
// Feed this interval to native poll. An empty resolver permits indefinite wait;
// a due deadline requires expire() before waiting again. Query does not advance time.
fn uint? Resolver.wait_ms(&self, ulong now)
{
    if (!self.valid()) return INVALID_RESOLVER~;
    if (self.clock_started && now < self.last_time) return INVALID_CLOCK~;
    if (!self.buffered.count || !self.deadline_active || self.paused) return uint::max;
    if (now >= self.deadline) return 0;
    return (uint)(self.deadline - now);
}

struct PendingStatus { uint count, duration_ms, remaining_ms; bool has_timeout, paused; }
fn PendingStatus? Resolver.status(&self, ulong now)
{
    uint remaining = self.wait_ms(now)!;
    return {.count = self.buffered.count, .duration_ms = self.timeout_ms, .remaining_ms = self.paused ? self.paused_remaining_ms : remaining, .has_timeout = self.deadline_active, .paused = self.paused};
}

// Timer arithmetic only. The tree adapter separately checks the live entity
// owner and watches its final release; these values do not retain an entity.
fn bool? Resolver.pause_timeout(&self, ulong now)
{
    if (!self.valid()) return INVALID_RESOLVER~;
    if (self.clock_started && now < self.last_time) return INVALID_CLOCK~;
    if (!self.deadline_active || self.paused) return false;
    self.paused_remaining_ms = now >= self.deadline ? 0 : (uint)(self.deadline - now);
    self.paused = true; self.deadline = 0; self.last_time = now; return true;
}
fn bool? Resolver.resume_timeout(&self, ulong now)
{
    if (!self.valid()) return INVALID_RESOLVER~;
    if (self.clock_started && now < self.last_time) return INVALID_CLOCK~;
    if (!self.paused) return false;
    if (now > ulong::max - self.paused_remaining_ms) return DEADLINE_EXHAUSTED~;
    self.deadline = now + self.paused_remaining_ms; self.last_time = now;
    self.paused = false; self.paused_remaining_ms = 0; return true;
}
