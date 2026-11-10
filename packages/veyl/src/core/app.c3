// Behavioral adaptation of GPUI Context::notify / observation and update scopes.
// Reference: Zed f0d896f2c18a543335eb155f729d36b624695591, app/context.rs,
// app/entity_map.rs, app.rs and subscription.rs. Original C3 implementation.
module gpui;
alias os = module platform;
import platform;
import ownership;

excuse { APP_CLOSED, APP_MOVED, STORE_MOVED, WRONG_APP, WRONG_THREAD,
         BORROW_CONFLICT, READ_ONLY, STALE_CONTEXT, CAPACITY, REENTRANT_FLUSH,
         ALREADY_INITIALIZED, GENERATION_EXHAUSTED, INVALID_CALLBACK, STALE_WATCH }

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

struct ScopeRecord { EntityId entity; ulong generation; bool active, writing; }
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
    bool active, running, global;
    typeid global_type;
}
struct Subscription { App* app; ulong app_identity, generation; uint slot; }
struct App
{
    App* anchor;
    ulong identity;
    uint thread, active_scopes, live_entities, live_stores, live_resources;
    bool closed, dirty, flushing;
    ScopeRecord[LIMIT] scopes;
    EntityId[LIMIT] pending;
    uint pending_count;
    ObserverSlot[LIMIT] observers;
    ReleaseSlot[LIMIT] release_watches;
    Clock clock;
    GlobalSlot[LIMIT] globals;
    GlobalScope[LIMIT] global_scopes;
    typeid[LIMIT] pending_globals;
    uint pending_globals_count;
    ulong global_order;
    bool global_mutating;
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
    self.thread = os::thread_id();
    self.clock = clock;
    self.dirty = true;
}

fn void cancel_slot(App* app, uint index) @private
{
    ObserverSlot* slot = &app.observers[index];
    slot.active = false;
    if (!slot.running && slot.state)
    {
        void* state = slot.state;
        DropFn drop = slot.drop;
        slot.state = null;
        slot.deliver = null;
        slot.drop = null;
        drop(state);
    }
}

fn void? App.close(&self)
{
    validate_app(self)!;
    if (self.global_mutating) return GLOBAL_BUSY~;
    if (self.active_scopes || self.flushing || self.live_entities || self.live_stores || self.live_resources)
    {
        return ownership::OWNERS_REMAIN~;
    }
    self.clear_globals(false)!;
    for (uint i = 0; i < LIMIT; i++) cancel_slot(self, i);
    foreach (&watch : self.release_watches) watch.active = false;
    self.pending_globals_count = 0;
    self.pending_count = 0;
    self.closed = true;
}

fn void? App.invalidate(&self) { validate_app(self)!; self.dirty = true; }
fn ulong? App.now(&self)
{
    validate_app(self)!;
    if (!self.clock) return INVALID_CALLBACK~;
    return self.clock();
}

// Internal adapters prevent app close until their explicit resource close.
fn void? attach_resource(App* app) @private
{
    validate_app(app)!;
    if (app.live_resources == uint::max) return CAPACITY~;
    app.live_resources++;
}
fn void detach_resource(App* app) @private { validate_app(app)!!; app.live_resources--; }
fn bool? App.needs_work(&self) { validate_app(self)!; return self.dirty || self.pending_count > 0 || self.pending_globals_count > 0; }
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
    for (uint index = 0; index < app.pending_count; index++)
    {
        if (app.pending[index].equals(id)) { app.dirty = true; return; }
    }
    if (app.pending_count == LIMIT) return CAPACITY~;
    app.pending[app.pending_count++] = id;
    app.dirty = true;
}

fn void retire_entity(App* app, EntityId id) @private
{
    validate_app(app)!!;
    app.live_entities--;
    record_release(app, id);
    for (uint i = 0; i < LIMIT; i++)
    {
        ObserverSlot* slot = &app.observers[i];
        if (slot.state && (slot.subject.equals(id) || slot.target.equals(id))) cancel_slot(app, i);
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
                            void* state, DeliverFn deliver, DropFn drop) @private
{
    validate_app(app)!;
    foreach (index, &slot : app.observers)
    {
        if (slot.state || slot.generation == ulong::max) continue;
        slot.generation++;
        slot.subject = subject;
        slot.target = target;
        slot.state = state;
        slot.deliver = deliver;
        slot.drop = drop;
        slot.active = true; slot.global = false;
        return {app, app.identity, slot.generation, (uint)index + 1};
    }
    return CAPACITY~;
}

fn void? Subscription.cancel(&self)
{
    if (!self.app) return;
    validate_app(self.app)!;
    if (self.app_identity == self.app.identity && self.slot && self.slot <= LIMIT)
    {
        ObserverSlot* slot = &self.app.observers[self.slot - 1];
        if (slot.generation == self.generation) cancel_slot(self.app, self.slot - 1);
    }
    *self = {};
}

fn uint? App.flush(&self)
{
    validate_app(self)!;
    if (self.flushing) return REENTRANT_FLUSH~;
    if (self.global_mutating) return GLOBAL_BUSY~;
    if (self.active_scopes) return BORROW_CONFLICT~;
    if (self.pending_count > LIMIT || self.pending_globals_count > LIMIT) return CAPACITY~;
    self.flushing = true;
    defer self.flushing = false;
    EntityId[LIMIT] batch = self.pending;
    uint count = self.pending_count;
    self.pending_count = 0;
    typeid[LIMIT] global_batch = self.pending_globals;
    uint global_count = self.pending_globals_count; self.pending_globals_count = 0;
    ulong[LIMIT] generations;
    foreach (index, slot : self.observers)
    {
        if (slot.active) generations[index] = slot.generation;
    }
    uint delivered = 0;
    fault first_error;
    for (uint n = 0; n < count; n++)
    {
        for (uint i = 0; i < LIMIT; i++)
        {
            ObserverSlot* slot = &self.observers[i];
            if (!slot.active || slot.global || slot.generation != generations[i] || !slot.subject.equals(batch[n])) continue;
            slot.running = true;
            if (catch err = slot.deliver(slot.state, self))
            {
                if (!first_error) first_error = err;
            }
            slot.running = false;
            if (!slot.active) cancel_slot(self, i);
            delivered++;
        }
    }
    for (uint n = 0; n < global_count; n++)
    {
        for (uint i = 0; i < LIMIT; i++)
        {
            ObserverSlot* slot = &self.observers[i];
            if (!slot.active || !slot.global || slot.generation != generations[i] || slot.global_type != global_batch[n]) continue;
            slot.running = true;
            if (catch err = slot.deliver(slot.state, self)) { if (!first_error) first_error = err; }
            slot.running = false;
            if (!slot.active) cancel_slot(self, i);
            delivered++;
        }
    }
    if (first_error) return first_error~;
    return delivered;
}
