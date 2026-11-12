module gpui;

fn CreationAdmission? reserve_creation(App* app) @private
{
    validate_app(app)!;
    if (app.global_mutating) return GLOBAL_BUSY~;
    effect_room(app)!;
    if (!app.creations) app.creations = mem::new(CreationState);
    bool exhausted = false;
    foreach (index, &slot : app.creations.slots)
    {
        if (slot.phase != CreationPhase.EMPTY) continue;
        if (slot.generation == ulong::max) { exhausted = true; continue; }
        slot.generation++; slot.phase = CreationPhase.HELD;
        app.reserved_creations++;
        return {app, app.identity, slot.generation, (uint)index + 1};
    }
    return exhausted ? GENERATION_EXHAUSTED~ : CAPACITY~;
}
fn CreationSlot*? creation_admission(CreationAdmission admission) @private
{
    validate_app(admission.app)!;
    if (admission.identity != admission.app.identity || !admission.app.creations ||
        !admission.slot || admission.slot > LIMIT) return STALE_CONTEXT~;
    CreationSlot* slot = &admission.app.creations.slots[admission.slot - 1];
    if (slot.phase != CreationPhase.HELD || slot.generation != admission.generation) return STALE_CONTEXT~;
    return slot;
}
fn void drop_created(App* app, CreatedPacket* packet) @private
{
    CreatedPacket owned = *packet; *packet = {};
    if (!owned.owner) return;
    bool previous = app.global_mutating; app.global_mutating = true;
    defer app.global_mutating = previous;
    owned.drop(owned.owner);
}
fn void cancel_creation_admission(CreationAdmission* admission) @private
{
    if (!admission.slot) return;
    App* app = admission.app;
    CreationSlot* slot = creation_admission(*admission)!!;
    CreatedPacket packet = slot.packet; slot.packet = {}; slot.phase = CreationPhase.EMPTY;
    app.reserved_creations--; *admission = {};
    drop_created(app, &packet);
}
fn void publish_creation_admission(CreationAdmission* admission) @private
{
    App* app = admission.app;
    CreationSlot* slot = creation_admission(*admission)!!;
    // The queue lease and both slots were admitted before any source transfer.
    // No allocation, callback or second fallible capacity admission occurs here.
    slot.phase = CreationPhase.QUEUED; app.creations.queued++; app.reserved_creations--;
    app.effects[app.effect_count++] = {EffectKind.CREATED, admission.slot - 1};
    app.dirty = true; *admission = {};
}
fn uint? validate_creations(App* app) @private
{
    if (!app.creations)
    {
        if (app.reserved_creations) return INVALID_EFFECT~;
        return 0;
    }
    uint held = 0;
    uint queued = 0;
    foreach (slot : app.creations.slots)
    {
        switch (slot.phase)
        {
            case EMPTY: if (slot.packet.owner) return INVALID_EFFECT~;
            case HELD: held++;
            case QUEUED:
                queued++;
                CreatedPacket packet = slot.packet;
                if (!slot.generation || !packet.owner || !packet.drop || !packet.check ||
                    !packet.entity.store || !packet.entity.value_type || !packet.check(packet.owner, app, packet.entity)!) return INVALID_EFFECT~;
        }
    }
    if (held != app.reserved_creations || queued != app.creations.queued) return INVALID_EFFECT~;
    return queued;
}
fn void take_created_batch(App* app, CreatedPacket* batch) @private
{
    if (!app.creations) return;
    foreach (index, &slot : app.creations.slots)
    {
        if (slot.phase != CreationPhase.QUEUED) continue;
        batch[index] = slot.packet; slot.packet = {}; slot.phase = CreationPhase.EMPTY;
    }
    app.creations.queued = 0; app.creations.inflight = batch;
}
fn void finish_created_batch(App* app, CreatedPacket* batch) @private
{
    if (app.creations) app.creations.inflight = null;
    for (uint i = 0; i < LIMIT; i++) drop_created(app, &batch[i]);
}
struct CreatedDelivery @private { ObserverSlot* observer; App* app; CreatedPacket* packet; }
fn void? invoke_created(void* delivery, void* window_scope) @private
{
    CreatedDelivery* current = delivery;
    current.observer.creation_deliver(current.observer.state, current.app, current.packet.owner, window_scope)!;
}
fn uint? deliver_created(App* app, CreatedPacket* packet) @private
{
    ulong[LIMIT] generations;
    uint[LIMIT] order;
    uint count = 0;
    foreach (index, slot : app.observers)
    {
        if (!slot.active || slot.kind != EffectKind.CREATED || slot.creation_type != packet.entity.value_type) continue;
        generations[index] = slot.generation;
        uint position = count;
        while (position && app.observers[order[position - 1]].order > slot.order)
        { order[position] = order[position - 1]; position--; }
        order[position] = (uint)index; count++;
    }
    uint delivered = 0;
    fault first_error;
    foreach (index : order[:count])
    {
        ObserverSlot* slot = &app.observers[index];
        if (!slot.active || slot.generation != generations[index] || slot.kind != EffectKind.CREATED ||
            slot.creation_type != packet.entity.value_type) continue;
        slot.running = true;
        CreatedDelivery delivery = {slot, app, packet};
        fault error;
        if (app.creation_bridge && packet.route.owner)
        { if (catch err = app.creation_bridge(app, packet.route, &delivery, &invoke_created)) error = err; }
        else { if (catch err = invoke_created(&delivery, null)) error = err; }
        if (error && !first_error) first_error = error;
        slot.running = false;
        if (!slot.active) cancel_slot(app, index);
        delivered++;
    }
    drop_created(app, packet);
    if (first_error) return first_error~;
    return delivered;
}
fn void retire_creation_route(App* app, WindowRoute route) @private
{
    if (!app.creations) return;
    foreach (&slot : app.creations.slots)
    { if (same_window_route(slot.packet.route, route)) slot.packet.route = {}; }
    if (app.creations.inflight)
    {
        for (uint i = 0; i < LIMIT; i++)
        { if (same_window_route(app.creations.inflight[i].route, route)) app.creations.inflight[i].route = {}; }
    }
}
fn void retire_creation_registry(App* app, void* registry, ulong identity) @private
{
    if (!app.creations) return;
    foreach (&slot : app.creations.slots)
    { if (slot.packet.route.owner == registry && slot.packet.route.registry == identity) slot.packet.route = {}; }
    if (app.creations.inflight)
    {
        for (uint i = 0; i < LIMIT; i++)
        {
            if (app.creations.inflight[i].route.owner == registry && app.creations.inflight[i].route.registry == identity)
            { app.creations.inflight[i].route = {}; }
        }
    }
}
fn void? App.discard_created(&self)
{
    validate_app(self)!;
    if (self.global_mutating) return GLOBAL_BUSY~;
    if (self.flushing) return REENTRANT_FLUSH~;
    if (self.active_scopes || self.reserved_creations || (self.current_windows && self.current_windows.depth)) return BORROW_CONFLICT~;
    validate_effects(self)!;
    CreatedPacket[LIMIT] batch;
    take_created_batch(self, &batch[0]);
    uint remaining = 0;
    foreach (effect : self.effects[:self.effect_count])
    { if (effect.kind != EffectKind.CREATED) self.effects[remaining++] = effect; }
    self.effect_count = remaining;
    finish_created_batch(self, &batch[0]);
}
