// Checked C3 adaptation of GPUI Entity/WeakEntity/Context access and lifetime.
// Original implementation; pinned source identities: docs/port-map.md.
module gpui::entity <Type>;
import gpui @public, ownership::lease @public;

enum State : uint { RESERVED, BUILDING, READY, CANCELLED }
struct Cell
{
    Type value;
    gpui::App* app;
    gpui::EntityId id;
    ulong revision;
    uint readers;
    bool writing;
    State state;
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
    bool queued=gpui::publish_dying_entity(self.app,self.id,Type,&self.value,self.state==State.READY);
    if (self.state == State.READY && !queued) drop_state(self.app, &self.value);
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
struct Reservation { Store* store; Pin pin; }
struct Construction { Context context; }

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
fn Entity? create(Store* store, Type value, State state = State.READY) @private
{
    validate_store(store)!;
    if (store.app.global_mutating) return gpui::GLOBAL_BUSY~;
    if (store.app.live_entities == uint::max) return gpui::CAPACITY~;
    gpui::WindowSeed seed;
    if (state==State.READY) seed=gpui::prepare_window_seed(store.app)!;
    defer gpui::cancel_window_seed(store.app,&seed);
    Pin pin = store.storage.new({ .value = value, .app = store.app, .state = state })!;
    Cell* cell = lease::access{Cell}(pin)!;
    cell.id = { (uptr)store, Type, pin.registry_identity,
                pin.registry.slots[pin.registry.leases[pin.lease - 1].slot].generation,
                pin.registry.leases[pin.lease - 1].slot + 1 };
    store.app.live_entities++;
    gpui::commit_window_seed(store.app,&seed,cell.id);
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
    Cell* cell = lease::access{Cell}(entity.pin)!;
    if (cell.state == State.CANCELLED) return gpui::ENTITY_CANCELLED~;
    return cell;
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
    Pin pin = self.pin.upgrade()!; defer catch pin.release()!!;
    if (lease::access{Cell}(pin)!.state == State.CANCELLED) return gpui::ENTITY_CANCELLED~;
    return {self.store, pin};
}

fn Context? begin(Entity entity, gpui::App* app, bool writing) @private
{
    Cell* cell = data_for(entity, app)!;
    if (cell.state != State.READY) return gpui::ENTITY_UNINITIALIZED~;
    if (cell.writing || (writing && cell.readers)) return gpui::BORROW_CONFLICT~;
    gpui::record_dependency(app,cell.id)!;
    Pin pin = entity.pin.clone()!;
    defer catch pin.release()!!;
    gpui::ScopeToken scope = gpui::begin_scope(app, cell.id, writing)!;
    if (writing) { cell.writing = true; }
    else { cell.readers++; }
    return {entity.store, pin, scope};
}

fn Cell*? checked_cell(Context context, bool writing = false) @private
{
    gpui::ScopeRecord* scope = gpui::validate_scope(context.scope, writing)!;
    Cell* cell = data_for({context.store, context.pin}, context.scope.app)!;
    if (!scope.entity.equals(cell.id)) return gpui::STALE_CONTEXT~;
    return cell;
}
fn Cell*? scoped_data(Context context, bool writing = false) @private
{
    Cell* cell = checked_cell(context, writing)!;
    if (cell.state != State.READY) return gpui::ENTITY_UNINITIALIZED~;
    return cell;
}

fn void? finish(Context* context) @private
{
    Cell* cell = checked_cell(*context)!;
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

// Original typed reservation/construction adaptation of pinned GPUI
// gpui.rs Reservation, app.rs reserve/insert and entity_map.rs Slot behavior.
fn Reservation? Store.reserve(&self) @nodiscard
{
    Entity entity = create(self, {}, State.RESERVED)!;
    return {entity.store, entity.pin};
}
fn Cell*? reserved_cell(Reservation reservation, bool building = false) @private
{
    Cell* cell = data_for({reservation.store, reservation.pin}, reservation.store ? reservation.store.app : null)!;
    if (cell.state == State.BUILDING && !building) return gpui::BORROW_CONFLICT~;
    if (cell.state != State.RESERVED && !(building && cell.state == State.BUILDING)) return gpui::RESERVATION_USED~;
    return cell;
}
fn gpui::EntityId? Reservation.id(self) => reserved_cell(self, true)!.id;
fn Reservation Reservation.take(&self) { Reservation result = *self; *self = {}; return result; }
fn void? Reservation.cancel(&self)
{
    if (!self.store) return;
    Cell* cell = reserved_cell(*self)!;
    cell.state = State.CANCELLED;
    self.pin.release()!; *self = {};
}
fn Cell*? insertion(Store* store, Reservation* reservation, Type* source, bool building = false) @private
{
    validate_store(store)!;
    if (store.app.global_mutating) return gpui::GLOBAL_BUSY~;
    if (!reservation) return gpui::INVALID_ENTITY_STATE~;
    if (reservation.store != store || reservation.pin.registry != &store.storage) return gpui::WRONG_APP~;
    Cell* cell = reserved_cell(*reservation, building)!;
    admit_source(store, source)!;
    return cell;
}
fn Entity? publish_reserved(Reservation* reservation, Type* source, Cell* cell) @private
{
    gpui::App* app=reservation.store.app;
    gpui::WindowSeed seed=gpui::prepare_window_seed(app,cell.id)!;
    defer gpui::cancel_window_seed(app,&seed);
    cell.value = *source; *source = {}; cell.state = State.READY;
    Entity result = {reservation.store, reservation.pin};
    gpui::commit_window_seed(result.store.app,&seed,cell.id);
    *reservation = {}; result.store.app.dirty = true; return result;
}
macro Entity? Store.insert(&self, Reservation* reservation, Type value)
{
    $assert !$defined(Type.dispose) : "Disposable reserved state requires explicit insert_adopt or checked construction";
    Cell* cell = insertion(self, reservation, &value)!;
    return publish_reserved(reservation, &value, cell);
}
fn Entity? Store.insert_adopt(&self, Reservation* reservation, Type* source) @nodiscard
{
    Cell* cell = insertion(self, reservation, source)!;
    return publish_reserved(reservation, source, cell);
}
fn Construction? begin_construction(Reservation reservation) @private
{
    Cell* cell = reserved_cell(reservation)!;
    if (reservation.store.app.global_mutating) return gpui::GLOBAL_BUSY~;
    if (cell.writing || cell.readers) return gpui::BORROW_CONFLICT~;
    Pin pin = reservation.pin.clone()!; defer catch pin.release()!!;
    gpui::ScopeToken scope = gpui::begin_scope(reservation.store.app, cell.id, true)!;
    cell.state = State.BUILDING; cell.writing = true;
    return {{reservation.store, pin, scope}};
}
fn Cell*? construction_cell(Construction construction) @private
{
    Cell* cell = checked_cell(construction.context, true)!;
    if (cell.state != State.BUILDING) return gpui::RESERVATION_USED~;
    return cell;
}
fn void end_construction(Construction* construction) @private
{
    Cell* cell = checked_cell(construction.context)!!;
    if (cell.state == State.BUILDING) cell.state = State.RESERVED;
    finish(&construction.context)!!;
}
fn gpui::EntityId? Construction.id(self) => construction_cell(self)!.id;
fn gpui::App*? Construction.app(self) { (void)construction_cell(self)!; return self.context.scope.app; }
fn Entity? Construction.entity(self)
{
    (void)construction_cell(self)!;
    return {self.context.store, self.context.pin.clone()!};
}
fn WeakEntity? Construction.weak_entity(self)
{
    (void)construction_cell(self)!;
    return {self.context.store, self.context.pin.downgrade()!};
}
macro Entity? Reservation.@construct(&self, Type* source; @body(Construction construction))
{
    (void)insertion(self.store, self, source)!;
    Construction construction = begin_construction(*self)!;
    defer end_construction(&construction);
    @body(construction);
    Cell* cell = insertion(self.store, self, source, true)!;
    return publish_reserved(self, source, cell);
}
