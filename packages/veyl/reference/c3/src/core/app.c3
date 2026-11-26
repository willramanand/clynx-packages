// Behavioral adaptation of GPUI Context::notify / observation and update scopes.
// Reference: Zed f0d896f2c18a543335eb155f729d36b624695591, app/context.rs,
// app/entity_map.rs, app.rs and subscription.rs. Original C3 implementation.
module gpui;
alias os = module platform;
import platform;
import ownership;
import platform::wake @public;

excuse { APP_CLOSED, APP_MOVED, STORE_MOVED, WRONG_APP, WRONG_THREAD,
         BORROW_CONFLICT, READ_ONLY, STALE_CONTEXT, CAPACITY, REENTRANT_FLUSH,
         ALREADY_INITIALIZED, GENERATION_EXHAUSTED, INVALID_CALLBACK, STALE_WATCH, INVALID_ENTITY_STATE,
         ENTITY_UNINITIALIZED, ENTITY_CANCELLED, RESERVATION_USED }

const LIMIT = 64;
ulong next_app_identity = 1;

struct EntityId
{
    uptr store;
    typeid value_type;
    ulong registry, generation;
    uint slot;
}
fn bool EntityId.equals(self, EntityId other) =>
    self.store == other.store && self.value_type == other.value_type &&
    self.registry == other.registry && self.generation == other.generation && self.slot == other.slot;

struct ScopeRecord
{
    EntityId entity;
    ulong generation;
    bool active, writing, notifying_borrow, notification_reserved;
}
struct ScopeToken { App* app; ulong app_identity, generation; uint slot; }
alias DeliverFn = fn void?(void* state, App* app);
alias DropFn = fn void(void* state);
alias Clock = fn ulong();
struct ObserverSlot
{
    EntityId subject, target;
    ulong generation;
    void* state;
    DeliverFn deliver;
    DropFn drop;
    bool active, running, pending;
    void* payload;typeid value_type;
    EffectKind kind;
    typeid global_type, event_type;
    EventDeliverFn event_deliver;
    ReleaseDeliver release_deliver;WindowNoticeDeliver window_deliver;
    KeyReportDeliver key_deliver;
    KeyInterceptDeliver intercept_deliver;
    FocusDeliver focus_deliver;FocusChangeKind focus_kind;WeakFocusHandle focus_watch;
    WindowNoticeKind lifecycle_kind;WindowRoute lifecycle_route;
    CreationDeliver creation_deliver;
    typeid creation_type;
    ulong order, after_event;
    ObserverCancelPrepare cancel_prepare; ObserverCancelNotify cancel_notify;
}
struct Subscription { App* app; ulong app_identity, generation; uint slot; }
// Private shared dependency boundary; UI/window types and native ABI stay out.
enum ChangeKind @private { ENTITY, GLOBAL, ALL }
struct Dependencies @private { EntityId[LIMIT] entities; typeid[LIMIT] globals; uint entity_count, global_count; }
struct DependencyCapture @private { Dependencies reads; bool[LIMIT] route_retired; bool active, recording, failed, changed; }
alias InvalidateFn @private = fn void(void* state, ChangeKind kind, EntityId entity, typeid global_type);
struct InvalidationSink @private { void* state; InvalidateFn invalidate; }
// Window refresh deadlines (animation): deadline returns the earliest pending
// absolute deadline (ulong::max: none) without side effects; promote marks
// every deadline <= now due. Installed by the UI window layer; they hold no
// App timer slot.
alias WindowDeadlineFn @private = fn ulong(App* app);
alias WindowPromoteFn @private = fn void(App* app, ulong now);
struct App
{
    App* anchor;
    ulong identity;
    uint thread, active_scopes, live_entities, live_stores, live_resources;
    bool closed, dirty, flushing;
    ScopeRecord[LIMIT] scopes;
    EntityId[LIMIT] pending;
    uint pending_count, reserved_notifications, reserved_creations;
    ObserverSlot[LIMIT] observers;
    ReleaseSlot[LIMIT] release_watches;
    Clock clock;
    GlobalSlot[LIMIT] globals;
    GlobalScope[LIMIT] global_scopes;
    typeid[LIMIT] pending_globals;
    uint pending_globals_count;
    ulong global_order;
    bool global_mutating;
    AppTextService text_service;
    Effect[EFFECT_LIMIT] effects;
    uint effect_count;
    ActivationPending[EFFECT_LIMIT] pending_activations;
    uint pending_activations_count;
    QueuedEvent[LIMIT] pending_events;
    uint pending_events_count;
    QueuedEvent* current_event;
    ulong event_serial, event_generation, observer_order;
    DeferredSlot[LIMIT] deferred;
    uint pending_deferred_count;
    ulong timer_order, timer_clock;
    bool timer_clock_started;
    TaskRegistry* tasks;
    uint pending_tasks_count;
    BackgroundEngine* background;
    FocusState* focus_state;
    CurrentWindowState* current_windows;
    CreationState* creations;
    CreationBridge creation_bridge;
    FrameState* frames;
    InternalDragBridge* internal_drag; // borrowed; explicit UI registry is an App resource
    ulong background_identity;
    DependencyCapture capture;
    DependencyReadObserver* dependency_reads;
    WindowLifecycleState* window_lifecycle;
    AppActionState* action_state;
    QuitState* quit_state;
    ActionCatalog* action_catalog;
    InvalidationSink[LIMIT] window_sinks;
    WindowDeadlineFn window_deadline;
    WindowPromoteFn window_promote;
}

fn void? validate_app(App* app) @private
{
    if (!app || !app.anchor || app.closed) return APP_CLOSED~;
    if (app.anchor != app) return APP_MOVED~;
    if (app.thread != os::thread_id()) return WRONG_THREAD~;
}

fn void? App.init(&self, Clock clock = &os::ticks)
{
    if (self.anchor) return ALREADY_INITIALIZED~;
    if (!clock) return INVALID_CALLBACK~;
    if (next_app_identity == ulong::max) return GENERATION_EXHAUSTED~;
    self.anchor = self;
    self.identity = next_app_identity++;
    scrub_async_app(self);
    self.thread = os::thread_id();
    self.clock = clock;
    self.dirty = true;
}

fn void cancel_slot(App* app, uint index) @private
{
    ObserverSlot* slot = &app.observers[index];
    if ((slot.active || slot.pending) && slot.cancel_notify) slot.cancel_notify(slot.state,app);
    slot.active = false;slot.pending=false;
    if(slot.kind==EffectKind.WINDOW_LIFECYCLE && slot.lifecycle_kind==WindowNoticeKind.PENDING_INPUT)pending_listener_cancelled(app,slot.lifecycle_route);
    if (!slot.running && slot.state)
    {
        void* state = slot.state;
        DropFn drop = slot.drop;
        slot.state = null;
        if(slot.kind==EffectKind.RELEASED)release_listener_cancelled(app,slot.subject);
        slot.deliver = null;
        slot.drop = null;slot.payload=null;slot.value_type={};slot.cancel_prepare=null;slot.cancel_notify=null;
        bool mutating=app.global_mutating;app.global_mutating=true;defer app.global_mutating=mutating;
        drop(state);
    }
}

fn void? close_preflight(App* self,uint allowed_owned_resources=0) @private
{
    validate_app(self)!;
    if (self.global_mutating) return GLOBAL_BUSY~;
    if (quit_busy(self)) return SHUTDOWN_BUSY~;
    if (self.dependency_reads) return BORROW_CONFLICT~;
    if (app_action_running(self)) return APP_ACTION_BUSY~;
    action_catalog_preflight(self)!;
    frame_close_preflight(self)!;
    if (self.active_scopes || self.reserved_creations || self.flushing || self.live_entities || self.live_stores || self.live_resources>allowed_owned_resources || (self.current_windows && self.current_windows.depth) || (self.tasks && self.tasks.live_leases) ||
        (self.background && (self.background.live_dedicated_leases || has_sender_owners(self.background))))
    {
        return ownership::OWNERS_REMAIN~;
    }
    validate_effects(self)!;
}

fn void? App.close(&self)
{
    close_preflight(self)!;
    frame_close(self);
    close_quit(self);
    self.shutdown_background()!;
    self.cancel_tasks()!;
    self.discard_deferred()!;
    self.discard_events()!;
    self.discard_created()!;
    for (uint i = 0; i < LIMIT; i++) cancel_slot(self, i);
    if (self.text_service.close) { self.text_service.close(self.text_service.state); self.text_service={}; }
    self.discard_releases()!;self.discard_window_notices()!;self.discard_keystrokes()!;
    self.clear_globals(false)!;
    foreach (&watch : self.release_watches) watch.active = false;
    self.pending_globals_count = 0;
    self.pending_count = 0;
    self.effect_count = 0;self.pending_activations_count=0;
    if (self.tasks) { mem::free(self.tasks); self.tasks = null; }
    if (self.focus_state) { self.focus_state.leases.close()!; mem::free(self.focus_state); self.focus_state=null; }
    if (self.current_windows) { mem::free(self.current_windows); self.current_windows=null; }
    if (self.creations) { mem::free(self.creations); self.creations=null; }
    close_lifecycle(self);
    if(self.action_state){mem::free(self.action_state);self.action_state=null;}
    close_action_catalog(self);
    if(self.action_catalog){mem::free(self.action_catalog);self.action_catalog=null;}
    release_async_app(self);
    self.closed = true;
}

fn void? App.invalidate(&self) { validate_app(self)!; self.dirty = true; invalidate_dependencies(self,ChangeKind.ALL); }
fn bool matches_dependency(Dependencies* reads, ChangeKind kind, EntityId entity={}, typeid global_type={}) @private
{
    if (kind == ChangeKind.ALL) return true;
    if (kind == ChangeKind.ENTITY)
    { foreach (id : reads.entities[:reads.entity_count]) if (id.equals(entity)) return true; }
    else { foreach (value_type : reads.globals[:reads.global_count]) if (value_type == global_type) return true; }
    return false;
}
fn void invalidate_dependencies(App* app, ChangeKind kind, EntityId entity={}, typeid global_type={}) @private
{
    invalidate_dependency_reads(app,kind,entity,global_type);
    if (app.capture.active && matches_dependency(&app.capture.reads,kind,entity,global_type)) app.capture.changed=true;
    foreach (sink : app.window_sinks) if (sink.state) sink.invalidate(sink.state,kind,entity,global_type);
}
fn void? record_dependency(App* app, EntityId entity={}, typeid global_type={}) @private
{
    record_dependency_reads(app,entity,global_type)!;
    if (!app.capture.active || !app.capture.recording) return;
    Dependencies* reads=&app.capture.reads;
    if (global_type)
    {
        foreach (value_type : reads.globals[:reads.global_count]) if (value_type == global_type) return;
        if (reads.global_count == LIMIT) { app.capture.failed=true; return CAPACITY~; }
        reads.globals[reads.global_count++]=global_type;
    }
    else
    {
        foreach (id : reads.entities[:reads.entity_count]) if (id.equals(entity)) return;
        if (reads.entity_count == LIMIT) { app.capture.failed=true; return CAPACITY~; }
        reads.entities[reads.entity_count++]=entity;
    }
}
fn ulong? App.now(&self)
{
    validate_app(self)!;
    if (!self.clock) return INVALID_CALLBACK~;
    volatile_dependency_reads(self);
    return self.clock();
}

// Internal adapters prevent app close until their explicit resource close.
fn void? attach_resource(App* app) @private
{
    validate_app(app)!;
    if (app.global_mutating) return GLOBAL_BUSY~;
    if (app.live_resources == uint::max) return CAPACITY~;
    app.live_resources++;
}
fn void detach_resource(App* app) @private { validate_app(app)!!; app.live_resources--; }
fn bool? App.needs_work(&self)
{
    validate_app(self)!;
    if (self.text_service.pending && self.text_service.pending(self.text_service.state)) return true;
    if (self.dirty || self.effect_count > 0) return true;
    return self.background ? self.background.signal.wait(0) : false;
}
fn bool? App.take_redraw(&self)
{
    validate_app(self)!;
    bool result = self.dirty;
    self.dirty = false;
    return result;
}

fn void? enqueue(App* app, EntityId id) @private
{
    validate_app(app)!;
    if (app.global_mutating) return GLOBAL_BUSY~;
    if (app.pending_count > LIMIT) return CAPACITY~;
    for (uint index = 0; index < app.pending_count; index++)
    {
        if (app.pending[index].equals(id)) { app.dirty = true; invalidate_dependencies(app,ChangeKind.ENTITY,id); return; }
    }
    if (app.reserved_notifications >= LIMIT - app.pending_count) return CAPACITY~;
    effect_room(app)!;
    uint index = app.pending_count++; app.pending[index] = id;
    append_effect(app, EffectKind.ENTITY, index);
    invalidate_dependencies(app,ChangeKind.ENTITY,id);
}

fn void retire_entity(App* app, EntityId id) @private
{
    validate_app(app)!!;
    app.live_entities--;
    retire_current_window_entity(app,id);
    record_release(app, id);
    invalidate_dependencies(app,ChangeKind.ENTITY,id);
    for (uint i = 0; i < LIMIT; i++)
    {
        ObserverSlot* slot = &app.observers[i];
        if (slot.state && (slot.target.equals(id) || (slot.subject.equals(id) && slot.kind!=EffectKind.RELEASED))) cancel_slot(app, i);
    }
    for (uint i = 0; i < LIMIT; i++)
    {
        if (app.deferred[i].state && app.deferred[i].target.equals(id)) cancel_deferred(app, i);
    }
    app.dirty = true;
}

fn ScopeToken? begin_scope(App* app, EntityId id, bool writing) @private
{
    validate_app(app)!;
    foreach (index, &slot : app.scopes)
    {
        if (slot.active || slot.generation == ulong::max) continue;
        slot.generation++;
        slot.entity = id;
        slot.active = true;
        slot.writing = writing;
        slot.notifying_borrow = false;
        slot.notification_reserved = false;
        app.active_scopes++;
        return {app, app.identity, slot.generation, (uint)index + 1};
    }
    return CAPACITY~;
}

fn ScopeRecord*? validate_scope(ScopeToken token, bool writing = false) @private
{
    validate_app(token.app)!;
    if (token.app_identity != token.app.identity || !token.slot || token.slot > LIMIT) return STALE_CONTEXT~;
    ScopeRecord* scope = &token.app.scopes[token.slot - 1];
    if (!scope.active || scope.generation != token.generation) return STALE_CONTEXT~;
    if (writing && !scope.writing) return READ_ONLY~;
    return scope;
}

fn void end_scope(ScopeToken token) @private
{
    ScopeRecord* scope = validate_scope(token)!!;
    scope.active = false;
    token.app.active_scopes--;
}

fn Subscription? subscribe(App* app, EntityId subject, EntityId target,
                            void* state, DeliverFn deliver, DropFn drop,bool pending=true) @private
{
    uint index=observer_room(app,pending)!;
    ObserverSlot* slot=&app.observers[index];slot.generation++;
    slot.subject=subject;slot.target=target;slot.state=state;slot.deliver=deliver;slot.drop=drop;
    slot.active=!pending;slot.pending=pending;slot.running=false;slot.kind=EffectKind.ENTITY;
    slot.payload=null;slot.value_type={};slot.order=++app.observer_order;slot.event_deliver=null;slot.focus_deliver=null;slot.focus_watch={};slot.focus_kind=FocusChangeKind.FOCUS;
    slot.cancel_prepare=null;slot.cancel_notify=null;slot.lifecycle_route={};
    volatile_dependency_reads(app);
    if(pending)queue_observer_activation(app,index,slot.generation);
    return {app,app.identity,slot.generation,index+1};
}

fn void? Subscription.cancel(&self)
{
    if (!self.app) return;
    validate_app(self.app)!;
    if (self.app_identity == self.app.identity && self.slot && self.slot <= LIMIT)
    {
        ObserverSlot* slot = &self.app.observers[self.slot - 1];
        if (slot.generation == self.generation)
        {
            if ((slot.active || slot.pending) && slot.cancel_prepare) slot.cancel_prepare(slot.state,self.app)!;
            cancel_slot(self.app, self.slot - 1);
        }
    }
    *self = {};
}

fn uint? App.flush(&self)
{
    validate_app(self)!;
    if (self.flushing) return REENTRANT_FLUSH~;
    if (app_action_running(self)) return APP_ACTION_BUSY~;
    if (self.global_mutating) return GLOBAL_BUSY~;
    if (self.active_scopes || self.reserved_creations || (self.current_windows && self.current_windows.depth)) return BORROW_CONFLICT~;
    validate_effects(self)!;
    if ((ulong)self.pending_events_count > ulong::max - self.event_generation) return GENERATION_EXHAUSTED~;
    pump_background(self)!;
    if (self.background) collect_background(self.background);
    promote_timers(self)!;
    if (self.text_service.wake) self.text_service.wake(self.text_service.state);
    self.flushing = true;
    defer self.flushing = false;
    EntityId[LIMIT] batch = self.pending;
    self.pending_count = 0;
    typeid[LIMIT] global_batch = self.pending_globals;
    self.pending_globals_count = 0;
    QueuedEvent[LIMIT] events = self.pending_events;
    self.pending_events = {}; self.pending_events_count = 0;
    Effect[EFFECT_LIMIT] effects = self.effects;
    uint count = self.effect_count; self.effect_count = 0;
    order_task_effects(self, effects[:count]);
    ActivationPending[EFFECT_LIMIT] activations=self.pending_activations;self.pending_activations_count=0;
    ReleaseSubject[LIFECYCLE_LIMIT] released;take_release_batch(self,&released[0]);
    defer drop_release_batch(self,&released[0]);
    WindowNotice[LIFECYCLE_LIMIT] window_notices;take_window_notice_batch(self,&window_notices[0]);
    defer drop_window_notice_batch(self,&window_notices[0]);
    KeyReportPacket*[KEY_REPORT_LIMIT] key_notices;take_key_report_batch(self,&key_notices[0]);
    defer drop_key_report_batch(self,&key_notices[0]);
    CreatedPacket[LIMIT] created;
    take_created_batch(self, &created[0]);
    defer finish_created_batch(self, &created[0]);
    self.pending_deferred_count = 0;
    self.pending_tasks_count = 0;
    ulong[LIMIT] generations;
    uint[LIMIT] order; uint observer_count = 0;
    foreach (index, slot : self.observers)
    {
        if (!slot.state) continue;
        generations[index] = slot.generation;
        uint position = observer_count;
        while (position && self.observers[order[position - 1]].order > slot.order)
        {
            order[position] = order[position - 1]; position--;
        }
        order[position] = (uint)index; observer_count++;
    }
    uint delivered = 0;
    fault first_error;
    foreach (effect : effects[:count])
    {
        if(effect.kind==EffectKind.KEYSTROKE)
        {
            uint? processed=deliver_key_report(self,key_notices[effect.index]);
            if(catch error=processed){if(!first_error)first_error=error;}else{delivered+=processed;}
            continue;
        }
        if(effect.kind==EffectKind.RELEASED)
        {
            uint? processed=deliver_released(self,&released[effect.index]);
            if(catch error=processed){if(!first_error)first_error=error;}else{delivered+=processed;}
            continue;
        }
        if(effect.kind==EffectKind.WINDOW_LIFECYCLE)
        {
            uint? processed=deliver_window_notice(self,window_notices[effect.index]);
            if(catch error=processed){if(!first_error)first_error=error;}else{delivered+=processed;}
            continue;
        }
        if(effect.kind==EffectKind.ACTIVATE){activate_observer(self,activations[effect.index]);continue;}
        if (effect.kind == EffectKind.CREATED)
        {
            uint? processed = deliver_created(self, &created[effect.index]);
            if (catch err = processed) { if (!first_error) first_error = err; }
            else { delivered += processed; }
            continue;
        }
        if (effect.kind == EffectKind.TASK)
        {
            delivered += run_task(self, effect.index);
            if (self.text_service.error)
            { fault error=self.text_service.error(self.text_service.state); if (error && !first_error) first_error=error; }
            continue;
        }
        if (effect.kind == EffectKind.DEFERRED)
        {
            uint? processed = run_deferred(self, effect.index);
            if (catch err = processed) { if (!first_error) first_error = err; }
            else { delivered += processed; }
            continue;
        }
        EventToken token;
        if (effect.kind == EffectKind.EVENT)
        {
            self.current_event = &events[effect.index]; self.event_generation++;
            token = {self, self.identity, self.event_generation};
        }
        foreach (i : order[:observer_count])
        {
            ObserverSlot* slot = &self.observers[i];
            if (!slot.active || slot.kind != effect.kind || slot.generation != generations[i]) continue;
            switch (effect.kind)
            {
                case ENTITY: if (!slot.subject.equals(batch[effect.index])) continue;
                case GLOBAL: if (slot.global_type != global_batch[effect.index]) continue;
                case EVENT:
                    QueuedEvent* event = &events[effect.index];
                    if (!slot.subject.equals(event.source) || slot.event_type != event.value_type || event.serial <= slot.after_event) continue;
                default: unreachable();
            }
            slot.running = true;
            fault error;
            if (effect.kind == EffectKind.EVENT)
            {
                if (catch err = slot.event_deliver(slot.state, self, token)) error = err;
            }
            else { if (catch err = slot.deliver(slot.state, self)) error = err; }
            if (error && !first_error) first_error = error;
            slot.running = false;
            if (!slot.active) cancel_slot(self, i);
            delivered++;
        }
        if (effect.kind == EffectKind.EVENT)
        {
            self.current_event = null;
            dispose_event(self, &events[effect.index]);
        }
    }
    if (self.text_service.wake) self.text_service.wake(self.text_service.state);
    if (self.text_service.error)
    { fault error=self.text_service.error(self.text_service.state); if (error && !first_error) first_error=error; }
    if (first_error) return first_error~;
    return delivered;
}
