// Checked C3 adaptation of GPUI Entity/WeakEntity/Context access and lifetime.
// Original implementation; pinned source identities: docs/port-map.md.
module gpui::entity <Type>;
import gpui @public, ownership::lease @public;

struct Cell
{
    Type value;
    gpui::App* app;
    gpui::EntityId id;
    ulong revision;
    uint readers;
    bool writing;
}
fn void drop_state(gpui::App* app, Type* state) @private
{
    $if $defined(Type.dispose):
        bool previous = app.global_mutating; app.global_mutating = true; defer app.global_mutating = previous;
        state.dispose(); *state = {};
    $endif
}
fn void Cell.dispose(&self)
{
    gpui::retire_entity(self.app, self.id);
    drop_state(self.app, &self.value);
}
alias Storage = lease::Registry{Cell};
alias Pin = lease::Owner{Cell};
alias WeakPin = lease::Weak{Cell};
struct Store
{
    Store* anchor;
    gpui::App* app;
    ulong app_identity;
    bool closed;
    Storage storage;
}
struct Entity { Store* store; Pin pin; }
struct WeakEntity { Store* store; WeakPin pin; }
struct Context { Store* store; Pin pin; gpui::ScopeToken scope; }

fn void? validate_store(Store* store) @private
{
    if (!store || !store.anchor || store.closed) return gpui::APP_CLOSED~;
    if (store.anchor != store) return gpui::STORE_MOVED~;
    gpui::validate_app(store.app)!;
    if (store.app_identity != store.app.identity) return gpui::WRONG_APP~;
}

fn void? Store.init(&self, gpui::App* app)
{
    gpui::validate_app(app)!;
    if (app.global_mutating) return gpui::GLOBAL_BUSY~;
    if (self.anchor) return gpui::ALREADY_INITIALIZED~;
    if (app.live_stores == uint::max) return gpui::CAPACITY~;
    self.anchor = self;
    self.app = app;
    self.app_identity = app.identity;
    app.live_stores++;
}

fn void? Store.close(&self)
{
    validate_store(self)!;
    self.storage.close()!;
    self.app.live_stores--;
    self.closed = true;
}

macro Entity? Store.new(&self, Type value)
{
    $assert !$defined(Type.dispose) : "Disposable entity state requires explicit adopt or typed resource operations";
    return create(self, value);
}
fn Entity? create(Store* store, Type value) @private
{
    validate_store(store)!;
    if (store.app.global_mutating) return gpui::GLOBAL_BUSY~;
    if (store.app.live_entities == uint::max) return gpui::CAPACITY~;
    Pin pin = store.storage.new({ .value = value, .app = store.app })!;
    Cell* cell = lease::access{Cell}(pin)!;
    cell.id = { (uptr)store, Type, pin.registry_identity,
                pin.registry.slots[pin.registry.leases[pin.lease - 1].slot].generation,
                pin.registry.leases[pin.lease - 1].slot + 1 };
    store.app.live_entities++;
    store.app.dirty = true;
    return {store, pin};
}
fn void? admit_source(Store* store, Type* source) @private
{
    validate_store(store)!;
    if (!source) return gpui::INVALID_ENTITY_STATE~;
    foreach (&slot : store.storage.slots)
    {
        if (slot.alive && source == &slot.value.value) return gpui::BORROW_CONFLICT~;
    }
}
fn Entity? Store.adopt(&self, Type* source) @nodiscard
{
    admit_source(self, source)!;
    Entity result = create(self, *source)!; *source = {}; return result;
}

fn Cell*? data_for(Entity entity, gpui::App* app) @private
{
    validate_store(entity.store)!;
    if (entity.store.app != app || entity.pin.registry != &entity.store.storage) return gpui::WRONG_APP~;
    return lease::access{Cell}(entity.pin);
}

fn gpui::EntityId? Entity.id(self, gpui::App* app) => data_for(self, app)!.id;
fn gpui::ReleaseWatch? Entity.watch_release(self, gpui::App* app) => gpui::watch_release(app, self.id(app)!);
fn Entity? Entity.clone(self)
{
    validate_store(self.store)!;
    (void)data_for(self, self.store.app)!;
    return {self.store, self.pin.clone()!};
}
fn Entity Entity.take(&self) { Entity result = *self; *self = {}; return result; }
fn void? Entity.release(&self)
{
    validate_store(self.store)!;
    self.pin.release()!;
    self.store = null;
}
fn WeakEntity? Entity.downgrade(self)
{
    validate_store(self.store)!;
    (void)data_for(self, self.store.app)!;
    return {self.store, self.pin.downgrade()!};
}
fn Entity? WeakEntity.upgrade(self)
{
    validate_store(self.store)!;
    if (self.pin.registry != &self.store.storage) return gpui::WRONG_APP~;
    return {self.store, self.pin.upgrade()!};
}

fn Context? begin(Entity entity, gpui::App* app, bool writing) @private
{
    Cell* cell = data_for(entity, app)!;
    if (cell.writing || (writing && cell.readers)) return gpui::BORROW_CONFLICT~;
    Pin pin = entity.pin.clone()!;
    defer catch pin.release()!!;
    gpui::ScopeToken scope = gpui::begin_scope(app, cell.id, writing)!;
    if (writing) { cell.writing = true; }
    else { cell.readers++; }
    return {entity.store, pin, scope};
}

fn Cell*? scoped_data(Context context, bool writing = false) @private
{
    gpui::ScopeRecord* scope = gpui::validate_scope(context.scope, writing)!;
    Cell* cell = data_for({context.store, context.pin}, context.scope.app)!;
    if (!scope.entity.equals(cell.id)) return gpui::STALE_CONTEXT~;
    return cell;
}

fn void? finish(Context* context) @private
{
    Cell* cell = scoped_data(*context)!;
    gpui::ScopeRecord* scope = gpui::validate_scope(context.scope)!;
    if (scope.writing) { cell.writing = false; }
    else { cell.readers--; }
    gpui::end_scope(context.scope);
    context.pin.release()!;
    *context = {};
}

macro Type? Context.read(self)
{
    $assert !$defined(Type.dispose) : "Disposable entity state requires explicit clone_owned or typed resource operations";
    return scoped_data(self)!.value;
}
fn ulong? Context.revision(self) => scoped_data(self)!.revision;
fn gpui::App*? Context.app(self) { (void)scoped_data(self)!; return self.scope.app; }
fn Entity? Context.entity(self) { (void)scoped_data(self)!; return {self.store, self.pin.clone()!}; }
fn WeakEntity? Context.weak_entity(self) { (void)scoped_data(self)!; return {self.store, self.pin.downgrade()!}; }

fn void? Context.notify(self)
{
    Cell* cell = scoped_data(self, true)!;
    if (cell.revision == ulong::max) return gpui::GENERATION_EXHAUSTED~;
    gpui::enqueue(self.scope.app, cell.id)!;
    cell.revision++;
}

macro void? Context.set(self, Type value)
{
    $assert !$defined(Type.dispose) : "Disposable entity state requires explicit adopt or typed resource operations";
    Cell* cell = scoped_data(self, true)!;
    self.notify()!; // admission precedes the write; faults leave old value intact
    cell.value = value;
}
macro Type? Context.clone_owned(self)
{
    $assert $defined(Type.clone) : "Entity state cloning requires an explicit clone method";
    return scoped_data(self)!.value.clone();
}
fn void? Context.adopt(self, Type* source)
{
    Cell* cell = scoped_data(self, true)!;
    admit_source(self.store, source)!;
    self.notify()!;
    Type old = cell.value; cell.value = *source; *source = {};
    drop_state(self.scope.app, &old);
}
fn Type? Context.take_state(self) @nodiscard
{
    Cell* cell = scoped_data(self, true)!;
    self.notify()!;
    Type result = cell.value; cell.value = {}; return result;
}

macro void? Entity.@read(self, gpui::App* app; @body(Context context))
{
    Context context = begin(self, app, false)!;
    defer finish(&context)!!;
    @body(context);
}

macro void? Entity.@update(self, gpui::App* app; @body(Context context))
{
    Context context = begin(self, app, true)!;
    defer finish(&context)!!;
    @body(context);
}

macro Type? Entity.read(self, gpui::App* app)
{
    Context context = begin(self, app, false)!;
    defer finish(&context)!!;
    return context.read();
}
macro Type? WeakEntity.read(self, gpui::App* app)
{
    Entity entity = self.upgrade()!;
    defer entity.release()!!;
    return entity.read(app);
}
