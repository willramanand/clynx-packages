// Original C3 adaptation of pinned GPUI App::defer. No Rust text copied.
module gpui;
excuse { STALE_DEFERRED }
enum DeferredPhase : uint { PENDING, RUNNING, COMPLETE, CANCELLED, FAILED, WAITING }
struct Deferred { App* app; ulong app_identity, generation; uint slot; }
struct DeferredStatus { DeferredPhase phase; fault error; bool has_deadline; ulong deadline_ms; }
alias DeferredDeliverFn = fn bool?(void* state, App* app, Deferred token);
struct DeferredSlot
{
    void* state;
    void* payload;
    typeid value_type;
    DeferredDeliverFn deliver;
    DropFn drop;
    EntityId target;
    ulong generation;
    bool queued, running, waiting;
    DeferredPhase phase;
    fault error;
    ulong deadline_ms, timer_order;
}
fn uint? deferred_room(App* app, void* source = null, bool waiting = false) @private
{
    validate_app(app)!;
    if (app.global_mutating) return GLOBAL_BUSY~;
    validate_timers(app)!;
    if (!waiting)
    {
        if (app.pending_deferred_count >= LIMIT) return CAPACITY~;
        effect_room(app)!;
    }
    bool exhausted = false;
    foreach (index, slot : app.deferred)
    {
        if (source && slot.payload == source) return INVALID_ENTITY_STATE~;
    }
    foreach (index, slot : app.deferred)
    {
        if (slot.queued || slot.running || slot.waiting) continue;
        if (slot.generation == ulong::max) { exhausted = true; continue; }
        return (uint)index;
    }
    return exhausted ? GENERATION_EXHAUSTED~ : CAPACITY~;
}
fn Deferred publish_deferred(App* app, uint index, EntityId target, typeid value_type,
    void* state, void* payload, DeferredDeliverFn deliver, DropFn drop, bool waiting = false, ulong deadline = 0, ulong now = 0) @private
{
    volatile_dependency_reads(app);
    ulong generation = app.deferred[index].generation + 1;
    app.deferred[index] = {.state = state, .payload = payload, .value_type = value_type,
        .deliver = deliver, .drop = drop, .target = target, .generation = generation,
        .queued = !waiting, .waiting = waiting, .phase = waiting ? DeferredPhase.WAITING : DeferredPhase.PENDING,
        .deadline_ms = deadline, .timer_order = waiting ? ++app.timer_order : 0};
    if (waiting) { app.timer_clock = now; app.timer_clock_started = true; }
    else { app.pending_deferred_count++; append_effect(app, EffectKind.DEFERRED, index); }
    return {app, app.identity, generation, index + 1};
}
fn DeferredSlot*? deferred_slot(Deferred token) @private
{
    validate_app(token.app)!;
    if (token.app_identity != token.app.identity || !token.slot || token.slot > LIMIT) return STALE_DEFERRED~;
    DeferredSlot* slot = &token.app.deferred[token.slot - 1];
    if (!token.generation || slot.generation != token.generation) return STALE_DEFERRED~;
    return slot;
}
fn void*? deferred_payload(Deferred token, typeid value_type) @private
{
    DeferredSlot* slot = deferred_slot(token)!;
    if (!token.app.flushing || !slot.running || !slot.payload || slot.value_type != value_type) return STALE_DEFERRED~;
    return slot.payload;
}
fn void drop_deferred(App* app, DeferredSlot* slot) @private
{
    if (!slot.state) return;
    void* state = slot.state; DropFn drop = slot.drop;
    slot.state = null; slot.payload = null; slot.deliver = null; slot.drop = null;
    bool previous = app.global_mutating; app.global_mutating = true; defer app.global_mutating = previous;
    drop(state);
}
fn void cancel_deferred(App* app, uint index) @private
{
    DeferredSlot* slot = &app.deferred[index];
    if ((!slot.queued && !slot.running && !slot.waiting) || slot.phase == DeferredPhase.CANCELLED) return;
    slot.phase = DeferredPhase.CANCELLED;
    slot.waiting = false;
    if (!slot.running) drop_deferred(app, slot);
}
fn DeferredStatus? Deferred.status(self)
{
    DeferredSlot* slot = deferred_slot(self)!;
    return {.phase = slot.phase, .error = slot.error, .has_deadline = slot.timer_order != 0, .deadline_ms = slot.deadline_ms};
}
fn void? Deferred.cancel(&self)
{
    if (!self.app) return;
    validate_app(self.app)!;
    if (self.app_identity == self.app.identity && self.slot && self.slot <= LIMIT && self.generation)
    {
        if (self.app.deferred[self.slot - 1].generation == self.generation) cancel_deferred(self.app, self.slot - 1);
    }
    *self = {};
}
fn Deferred Deferred.take(&self) { Deferred result = *self; *self = {}; return result; }
fn void? Deferred.detach(&self)
{
    if (!self.app) return;
    (void)deferred_slot(*self)!; *self = {};
}
fn uint? run_deferred(App* app, uint index) @private
{
    DeferredSlot* slot = &app.deferred[index]; slot.queued = false;
    if (slot.phase == DeferredPhase.CANCELLED) return 0;
    slot.running = true; slot.phase = DeferredPhase.RUNNING;
    Deferred token = {app, app.identity, slot.generation, index + 1};
    bool invoked = false; fault error;
    bool? processed = slot.deliver(slot.state, app, token);
    if (catch err = processed) { error = err; }
    else { invoked = processed; }
    slot.running = false; slot.error = error;
    if (error) { slot.phase = DeferredPhase.FAILED; }
    else if (slot.phase != DeferredPhase.CANCELLED) { slot.phase = DeferredPhase.COMPLETE; }
    drop_deferred(app, slot);
    if (error) return error~;
    return invoked ? 1 : 0;
}
fn void? App.discard_deferred(&self)
{
    validate_app(self)!;
    if (self.global_mutating) return GLOBAL_BUSY~;
    if (self.flushing) return REENTRANT_FLUSH~;
    if (self.active_scopes) return BORROW_CONFLICT~;
    validate_effects(self)!;
    validate_timers(self)!;
    uint[LIMIT] indices; uint count = 0; uint remaining = 0;
    foreach (effect : self.effects[:self.effect_count])
    {
        if (effect.kind == EffectKind.DEFERRED) { indices[count++] = effect.index; }
        else { self.effects[remaining++] = effect; }
    }
    self.effect_count = remaining; self.pending_deferred_count = 0;
    foreach (index : indices[:count]) { cancel_deferred(self, index); self.deferred[index].queued = false; }
    cancel_waiting_timers(self);
    if (count) self.dirty = true;
}
