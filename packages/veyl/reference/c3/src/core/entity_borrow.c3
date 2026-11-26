// Scoped adaptation of pinned GPUI GpuiBorrow (app.rs:3632), Zed Industries,
// Apache-2.0, f0d896f2c18a543335eb155f729d36b624695591. Original C3 ownership
// and queue reservation logic; explicit App.flush replaces finish_update.
module gpui::entity <Type>;
import gpui @public, ownership::lease @public;

struct BorrowScope @private { Context context; }
// A copied expiring view, not an independently owned lease or close authority.
struct MutableBorrow { BorrowScope borrow; }

fn Cell*? borrow_data(MutableBorrow value, bool writing = false) @private
{
    gpui::ScopeRecord* scope = gpui::validate_scope(value.borrow.context.scope, true)!;
    if (!scope.notifying_borrow) return gpui::STALE_CONTEXT~;
    Cell* cell = scoped_data(value.borrow.context, true)!;
    if (writing && cell.app.global_mutating) return gpui::GLOBAL_BUSY~;
    return cell;
}

fn BorrowScope? begin_mutable_borrow(Entity entity, gpui::App* app) @private
{
    Cell* cell = data_for(entity, app)!;
    if (cell.state != State.READY) return gpui::ENTITY_UNINITIALIZED~;
    if (cell.writing || cell.readers) return gpui::BORROW_CONFLICT~;
    if (cell.revision == ulong::max) return gpui::GENERATION_EXHAUSTED~;
    bool fresh = gpui::borrow_notification_room(app, cell.id)!;
    // Existing begin supplies the strong pin, checked scope and dependency
    // capture. No reservation is held if any of these admissions fails.
    Context context = begin(entity, app, true)!;
    gpui::hold_borrow_notification(context.scope, fresh);
    return {context};
}

fn void finish_mutable_borrow(BorrowScope* borrow) @private
{
    Cell* cell = borrow_data({*borrow})!!;
    cell.revision++;
    gpui::publish_borrow_notification(borrow.context.scope);
    finish(&borrow.context)!!;
    *borrow = {};
}

macro void? Entity.@as_mut(self, gpui::App* app; @body(MutableBorrow value))
{
    BorrowScope scope = begin_mutable_borrow(self, app)!;
    defer finish_mutable_borrow(&scope);
    // Keep cleanup authority separate from the caller's copied view.
    MutableBorrow value = {scope};
    @body(value);
}

fn gpui::App*? MutableBorrow.app(self) => borrow_data(self)!.app;
fn ulong? MutableBorrow.revision(self) => borrow_data(self)!.revision;
fn Entity? MutableBorrow.entity(self)
{
    (void)borrow_data(self)!;
    Context context = self.borrow.context;
    return {context.store, context.pin.clone()!};
}
fn WeakEntity? MutableBorrow.weak_entity(self)
{
    (void)borrow_data(self)!;
    Context context = self.borrow.context;
    return {context.store, context.pin.downgrade()!};
}
macro Type? MutableBorrow.read(self)
{
    $assert !$defined(Type.dispose) : "Disposable mutable borrow state requires explicit clone_owned or typed resource operations";
    return borrow_data(self)!.value;
}
macro void? MutableBorrow.set(self, Type value)
{
    $assert !$defined(Type.dispose) : "Disposable mutable borrow state requires explicit adopt or typed resource operations";
    borrow_data(self, true)!.value = value;
}
macro Type? MutableBorrow.clone_owned(self)
{
    $assert $defined(Type.clone) : "Mutable borrow cloning requires an explicit clone method";
    return borrow_data(self)!.value.clone();
}
fn void? MutableBorrow.adopt(self, Type* source)
{
    Cell* cell = borrow_data(self, true)!;
    admit_source(self.borrow.context.store, source)!;
    Type old = cell.value;
    cell.value = *source;
    *source = {};
    drop_state(cell.app, &old);
}
fn Type? MutableBorrow.take_state(self) @nodiscard
{
    Cell* cell = borrow_data(self, true)!;
    Type result = cell.value;
    cell.value = {};
    return result;
}
