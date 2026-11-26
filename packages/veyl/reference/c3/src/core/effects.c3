// Original C3 adaptation of GPUI's ordered Notify/Emit/global effects.
// Pinned source identities and selected semantics: docs/port-map.md.
module gpui;
excuse { INVALID_EFFECT, STALE_EVENT }
const EFFECT_LIMIT = LIMIT * 6;
enum EffectKind : uint { ENTITY, GLOBAL, EVENT, DEFERRED, TASK, CREATED, ACTIVATE, RELEASED, WINDOW_LIFECYCLE, WINDOW_FOCUS, KEYSTROKE, KEY_INTERCEPT, MISSING_GLYPH, APP_ACTION }
struct Effect { EffectKind kind; uint index; }
alias EventDeliverFn = fn void?(void* state, App* app, EventToken token);
struct QueuedEvent
{
    EntityId source;
    typeid value_type;
    void* payload;
    DropFn drop;
    ulong serial;
}
struct EventToken { App* app; ulong app_identity, generation; }

fn void? effect_room(App* app,uint extra=1) @private
{
    if(app.effect_count>EFFECT_LIMIT)return CAPACITY~;
    uint room=EFFECT_LIMIT-app.effect_count;
    if(app.reserved_notifications>room)return CAPACITY~;room-=app.reserved_notifications;
    if(app.reserved_creations>room)return CAPACITY~;room-=app.reserved_creations;
    uint releases=release_reservations(app);if(releases>room)return CAPACITY~;room-=releases;
    uint pending=pending_input_reservations(app);if(pending>room)return CAPACITY~;room-=pending;
    uint keys=key_report_reservations(app);if(keys>room)return CAPACITY~;room-=keys;
    if(extra>room)return CAPACITY~;
}
fn void append_effect(App* app, EffectKind kind, uint index) @private
{
    effect_room(app)!!; app.effects[app.effect_count++] = {kind, index}; app.dirty = true;
}
fn void? validate_effects(App* app) @private
{
    if (app.pending_count > LIMIT || app.pending_globals_count > LIMIT || app.pending_events_count > LIMIT || app.pending_deferred_count > LIMIT || app.pending_tasks_count > LIMIT || app.effect_count > EFFECT_LIMIT || app.pending_activations_count>EFFECT_LIMIT) return CAPACITY~;
    if (app.reserved_notifications > LIMIT - app.pending_count ||
        app.reserved_notifications > EFFECT_LIMIT - app.effect_count ||
        app.reserved_creations > EFFECT_LIMIT - app.effect_count - app.reserved_notifications) return INVALID_EFFECT~;
    uint reserved = 0;
    foreach (scope : app.scopes)
    {
        if (scope.notification_reserved)
        {
            if (!scope.active || !scope.writing || !scope.notifying_borrow) return INVALID_EFFECT~;
            reserved++;
        }
        if (scope.notifying_borrow && (!scope.active || !scope.writing)) return INVALID_EFFECT~;
    }
    if (reserved != app.reserved_notifications) return INVALID_EFFECT~;
    validate_lifecycle(app)!;
    validate_key_reports(app)!;
    if(release_reservations(app)>EFFECT_LIMIT-app.effect_count-app.reserved_notifications-app.reserved_creations)return INVALID_EFFECT~;
    if(pending_input_reservations(app)>EFFECT_LIMIT-app.effect_count-app.reserved_notifications-app.reserved_creations-release_reservations(app))return INVALID_EFFECT~;
    uint release_count=app.window_lifecycle ? app.window_lifecycle.release_count : 0;
    uint notice_count=app.window_lifecycle ? app.window_lifecycle.notice_count : 0;
    uint key_count=app.window_lifecycle && app.window_lifecycle.keys ? app.window_lifecycle.keys.queued:0;
    effect_room(app,0)!;
    uint created_count = validate_creations(app)!;
    if (app.effect_count != app.pending_count + app.pending_globals_count + app.pending_events_count + app.pending_deferred_count + app.pending_tasks_count + created_count + app.pending_activations_count + release_count + notice_count + key_count) return INVALID_EFFECT~;
    bool[LIMIT] entities, globals, events, deferred, tasks, created;
    bool[EFFECT_LIMIT] activations;bool[LIFECYCLE_LIMIT] releases,notices;
    bool[KEY_REPORT_LIMIT] keys;
    foreach (effect : app.effects[:app.effect_count])
    {
        switch (effect.kind)
        {
            case KEYSTROKE:
                if(!app.window_lifecycle || !app.window_lifecycle.keys || effect.index>=KEY_REPORT_LIMIT || keys[effect.index] || !app.window_lifecycle.keys.slots[effect.index].ready)return INVALID_EFFECT~;
                keys[effect.index]=true;
            case ENTITY:
                if (effect.index >= app.pending_count || entities[effect.index]) return INVALID_EFFECT~;
                entities[effect.index] = true;
            case GLOBAL:
                if (effect.index >= app.pending_globals_count || globals[effect.index]) return INVALID_EFFECT~;
                globals[effect.index] = true;
            case EVENT:
                if (effect.index >= app.pending_events_count || events[effect.index]) return INVALID_EFFECT~;
                QueuedEvent* event = &app.pending_events[effect.index];
                if (!event.payload || !event.drop || !event.serial || event.serial > app.event_serial) return INVALID_EFFECT~;
                events[effect.index] = true;
            case DEFERRED:
                if (effect.index >= LIMIT || deferred[effect.index]) return INVALID_EFFECT~;
                DeferredSlot* slot = &app.deferred[effect.index];
                if (slot.phase != DeferredPhase.PENDING && slot.phase != DeferredPhase.CANCELLED) return INVALID_EFFECT~;
                if (!slot.queued || !slot.generation || (slot.phase != DeferredPhase.CANCELLED && (!slot.state || !slot.payload || !slot.deliver || !slot.drop))) return INVALID_EFFECT~;
                deferred[effect.index] = true;
            case TASK:
                if (!app.tasks || effect.index >= LIMIT || tasks[effect.index]) return INVALID_EFFECT~;
                TaskSlot* task = &app.tasks.slots[effect.index];
                if (!task.occupied || !task.queued || (task.phase != TaskPhase.PENDING && task.phase != TaskPhase.CANCELLED)) return INVALID_EFFECT~;
                if (task.phase == TaskPhase.PENDING && (!task.capture || !task.state || !task.output || !task.poll)) return INVALID_EFFECT~;
                tasks[effect.index] = true;
            case RELEASED:
                if(!app.window_lifecycle || effect.index>=LIFECYCLE_LIMIT || releases[effect.index] || app.window_lifecycle.subjects[effect.index].phase!=ReleasePhase.QUEUED)return INVALID_EFFECT~;
                releases[effect.index]=true;
            case WINDOW_LIFECYCLE:
                if(!app.window_lifecycle || effect.index>=LIFECYCLE_LIMIT || notices[effect.index] || !app.window_lifecycle.ready_notices[effect.index])return INVALID_EFFECT~;
                notices[effect.index]=true;
            case ACTIVATE:
                if(effect.index>=app.pending_activations_count || activations[effect.index])return INVALID_EFFECT~;
                ActivationPending pending=app.pending_activations[effect.index];
                if(pending.slot>=LIMIT || !pending.generation || pending.generation>app.observers[pending.slot].generation)return INVALID_EFFECT~;
                activations[effect.index]=true;
            case CREATED:
                if (!app.creations || effect.index >= LIMIT || created[effect.index] ||
                    app.creations.slots[effect.index].phase != CreationPhase.QUEUED) return INVALID_EFFECT~;
                created[effect.index] = true;
            default: return INVALID_EFFECT~;
        }
    }
}
fn void? event_room(App* app, void* source = null) @private
{
    validate_app(app)!;
    if (app.global_mutating) return GLOBAL_BUSY~;
    if (app.pending_events_count >= LIMIT) return CAPACITY~;
    effect_room(app)!;
    if (app.event_serial == ulong::max) return GENERATION_EXHAUSTED~;
    if (source)
    {
        if (app.current_event && app.current_event.payload == source) return INVALID_EFFECT~;
        foreach (event : app.pending_events[:app.pending_events_count]) { if (event.payload == source) return INVALID_EFFECT~; }
    }
}
fn void queue_event(App* app, EntityId source, typeid value_type, void* payload, DropFn drop) @private
{
    event_room(app)!!;
    uint index = app.pending_events_count++;
    app.pending_events[index] = {source, value_type, payload, drop, ++app.event_serial};
    append_effect(app, EffectKind.EVENT, index);
}
fn QueuedEvent*? event_scope(EventToken token, typeid value_type) @private
{
    validate_app(token.app)!;
    if (token.app.identity != token.app_identity || !token.app.flushing || !token.app.current_event ||
        token.generation != token.app.event_generation || token.app.current_event.value_type != value_type) return STALE_EVENT~;
    return token.app.current_event;
}
fn void dispose_event(App* app, QueuedEvent* event) @private
{
    if (!event.payload) return;
    void* payload = event.payload; DropFn drop = event.drop; *event = {};
    bool previous = app.global_mutating; app.global_mutating = true; defer app.global_mutating = previous;
    drop(payload);
}
fn void? App.discard_events(&self)
{
    validate_app(self)!;
    if (self.global_mutating) return GLOBAL_BUSY~;
    if (self.flushing) return REENTRANT_FLUSH~;
    if (self.active_scopes) return BORROW_CONFLICT~;
    validate_effects(self)!;
    QueuedEvent[LIMIT] batch = self.pending_events; uint count = self.pending_events_count;
    self.pending_events = {}; self.pending_events_count = 0;
    uint remaining = 0;
    foreach (effect : self.effects[:self.effect_count])
    {
        if (effect.kind != EffectKind.EVENT) self.effects[remaining++] = effect;
    }
    self.effect_count = remaining;
    foreach (&event : batch[:count]) dispose_event(self, event);
    if (count) self.dirty = true;
}
