// High-level AppContext construction is separate from raw Store storage.
module gpui::entity <Type>;
import gpui @public, ownership::lease @public;
struct CreatedOwner @private { Entity entity; }
struct CreationStage @private { gpui::CreationAdmission admission; }
fn void drop_created_owner(void* payload) @private
{
    CreatedOwner* owner = payload;
    owner.entity.release()!!; mem::free(owner);
}
fn bool? check_created_owner(void* payload, gpui::App* app, gpui::EntityId expected) @private
{
    CreatedOwner* owner = payload;
    Cell* cell = data_for(owner.entity, app)!;
    return cell.state == State.READY && cell.id.equals(expected);
}
fn CreationStage? prepare_creation(Reservation reservation) @private
{
    Cell* cell = reserved_cell(reservation)!;
    gpui::App* app = reservation.store.app;
    gpui::CreationAdmission admission = gpui::reserve_creation(app)!;
    defer catch gpui::cancel_creation_admission(&admission);
    Pin pin = reservation.pin.clone()!;
    defer catch pin.release()!!;
    CreatedOwner* owner = mem::new(CreatedOwner);
    defer catch mem::free(owner);
    owner.entity = {reservation.store, pin};
    gpui::CreationSlot* slot = gpui::creation_admission(admission)!;
    slot.packet = {cell.id, owner, &drop_created_owner, &check_created_owner, gpui::active_window_route(app)};
    return {admission};
}
fn void cancel_creation(CreationStage* stage) @private
{ gpui::cancel_creation_admission(&stage.admission); }
fn void publish_creation(CreationStage* stage) @private
{ gpui::publish_creation_admission(&stage.admission); }
macro Entity? create_with_creation(Store* store, Type value) @private
{
    $assert !$defined(Type.dispose) : "Disposable entity state requires explicit adopt or typed resource operations";
    return adopt_with_creation(store, &value);
}
fn Entity? adopt_with_creation(Store* store, Type* source) @private
{
    admit_source(store, source)!;
    Reservation reservation = store.reserve()!;
    defer if (reservation.store) reservation.cancel()!!;
    CreationStage stage = prepare_creation(reservation)!;
    defer cancel_creation(&stage);
    Entity result = store.insert_adopt(&reservation, source)!;
    publish_creation(&stage);
    return result;
}
