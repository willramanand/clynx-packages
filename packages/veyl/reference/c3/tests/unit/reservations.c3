module reservation_checks;
import gpui @public, gpui::entity @public, ownership, std::io, libc;
struct Value { uint number; }
alias Values = entity::Store{Value};
alias Item = entity::Entity{Value};
alias Weak = entity::WeakEntity{Value};
alias Reservation = entity::Reservation{Value};
alias Construction = entity::Construction{Value};
alias Context = entity::Context{Value};
excuse { EXPECTED_EXIT }
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("RESERVATION CHECK FAILED: %s", message); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch err = #expression) return err == expected;
    return false;
}
fn void values()
{
    gpui::App app; app.init()!!; Values values; values.init(&app)!!;
    Reservation reservation = values.reserve()!!; Reservation copied = reservation;
    gpui::EntityId identity = reservation.id()!!;
    check(identity.store == (uptr)&values && identity.value_type == Value && app.live_entities == 1 && !app.effect_count,
        "Reservation owns one typed identity before state without notification");
    check(@fault_is(values.close(), ownership::OWNERS_REMAIN) && @fault_is(app.close(), ownership::OWNERS_REMAIN),
        "Pending reservation preserves store/app lifetime preconditions");
    Value candidate = {7}; Item escaped; Weak weak; Construction saved;
    Item item = reservation.@construct(&candidate; Construction context)
    {
        saved = context; escaped = context.entity()!!; weak = context.weak_entity()!!;
        check(context.id()!!.equals(identity) && escaped.id(&app)!!.equals(identity) && context.app()!! == &app,
            "Construction exposes the same checked identity and app before insertion");
        check(@fault_is(escaped.read(&app), gpui::ENTITY_UNINITIALIZED) &&
            @fault_is(context.context.read(), gpui::ENTITY_UNINITIALIZED), "Unfinished state cannot be read through entity or forged ordinary context");
        check(@fault_is(reservation.cancel(), gpui::BORROW_CONFLICT) &&
            @fault_is(values.insert(&reservation, {9}), gpui::BORROW_CONFLICT), "Construction excludes recursive cancellation/insertion");
        check(@fault_is(app.flush(), gpui::BORROW_CONFLICT), "Construction scope prevents observer delivery");
        uint thread = app.thread; app.thread++;
        check(@fault_is(context.id(), gpui::WRONG_THREAD), "Construction identity keeps ordinary runtime thread checks"); app.thread = thread;
    }!!;
    check(!reservation.store && !candidate.number && item.id(&app)!!.equals(identity) && escaped.read(&app)!!.number == 7,
        "Successful construction adopts candidate and reservation lease without changing identity");
    check(@fault_is(saved.id(), gpui::STALE_CONTEXT) && !app.active_scopes, "Copied construction context expires on normal exit");
    check(@fault_is(copied.cancel(), gpui::RESERVATION_USED) && @fault_is(copied.id(), gpui::RESERVATION_USED) && item.read(&app)!!.number == 7,
        "Copied consumed reservation cannot release or replace inserted state");
    item.release()!!; escaped.release()!!;
    check(@fault_is(weak.upgrade(), ownership::STALE_HANDLE), "Weak construction identity expires on final entity release");
    Reservation next = values.reserve()!!;
    check(!next.id()!!.equals(identity) && @fault_is(copied.id(), ownership::STALE_HANDLE), "Slot/lease reuse cannot revive consumed reservation");
    Reservation moved = next.take(); check(!next.store, "Explicit reservation take clears source");
    Value plain = {42}; Item ready = values.insert(&moved, plain)!!;
    check(plain.number == 42 && !moved.store && ready.read(&app)!!.number == 42, "Value insertion copies input and transfers the reservation");
    ready.release()!!; values.close()!!; app.close()!!;
}
struct Resource { uint id; bool owned; }
alias Resources = entity::Store{Resource};
alias OwnedItem = entity::Entity{Resource};
alias OwnedReservation = entity::Reservation{Resource};
alias OwnedConstruction = entity::Construction{Resource};
uint owned, disposed, dispose_calls;
fn Resource make(uint id) { owned++; return {id, true}; }
fn void Resource.dispose(&self)
{
    dispose_calls++;
    if (self.owned) { check(owned > 0, "Resource ownership disposed once"); owned--; disposed++; self.owned = false; }
}
fn void? failed_build(OwnedReservation* reservation, Resource* candidate, OwnedItem* escaped, OwnedConstruction* saved)
{
    (void)reservation.@construct(candidate; OwnedConstruction context)
    {
        *escaped = context.entity()!; *saved = context;
        candidate.id = 9; return EXPECTED_EXIT~;
    }!;
}
fn void cancellation_and_failure()
{
    owned = disposed = dispose_calls = 0;
    gpui::App app; app.init()!!; Resources resources; resources.init(&app)!!;
    OwnedReservation empty = resources.reserve()!!; empty.cancel()!!;
    check(!dispose_calls && !app.live_entities, "Cancellation never disposes uninstalled empty state");
    OwnedReservation reservation = resources.reserve()!!;
    gpui::EntityId identity = reservation.id()!!;
    Resource candidate = make(1); OwnedItem escaped; OwnedConstruction saved;
    check(@fault_is(failed_build(&reservation, &candidate, &escaped, &saved), EXPECTED_EXIT) && candidate.owned && candidate.id == 9 &&
        reservation.id()!!.equals(identity) && !app.active_scopes && !disposed,
        "Failed builder preserves reservation and caller-owned mutated candidate");
    check(@fault_is(saved.id(), gpui::STALE_CONTEXT), "Fault exit retires construction context");
    gpui::ReleaseWatch watch = escaped.watch_release(&app)!!;
    entity::WeakEntity{Resource} weak = escaped.downgrade()!!;
    reservation.cancel()!!;
    check(!disposed && !watch.status()!!.released && @fault_is(escaped.clone(), gpui::ENTITY_CANCELLED) &&
        @fault_is(weak.upgrade(), gpui::ENTITY_CANCELLED), "Cancellation rejects escaped future identity while its explicit lease remains");
    escaped.release()!!;
    check(watch.status()!!.released && @fault_is(weak.upgrade(), ownership::STALE_HANDLE) && !dispose_calls,
        "Final abandoned-handle release signals watch without dropping caller state"); watch.cancel()!!;
    candidate.dispose(); check(!owned && disposed == 1 && dispose_calls == 1, "Failed candidate remains caller-owned until explicit disposal");
    OwnedReservation retry = resources.reserve()!!; Resource state = make(2); OwnedItem future; OwnedConstruction previous;
    check(@fault_is(failed_build(&retry, &state, &future, &previous), EXPECTED_EXIT), "Second builder returns deliberate fault");
    OwnedItem ready = resources.insert_adopt(&retry, &state)!!;
    check(!retry.store && !state.owned && ready.id(&app)!!.equals(future.id(&app)!!), "Failed construction can be retried with direct owned insertion");
    future.release()!!; ready.release()!!; check(!owned && disposed == 2, "Inserted resource disposes once after all future handles release");
    resources.close()!!; app.close()!!;
}
fn Item? construct_empty(Reservation* reservation, Value* candidate)
{
    return reservation.@construct(candidate; Construction context) { (void)context.id()!; };
}
fn void nested_scopes(Item item, gpui::App* app, Reservation* reservation, Value* candidate, uint depth)
{
    item.@read(app; Context context)
    {
        if (depth == gpui::LIMIT)
        {
            check(@fault_is(construct_empty(reservation, candidate), gpui::CAPACITY) && candidate.number == 99 && reservation.id()!!.slot,
                "Full shared scope table preserves candidate/reservation on construction admission failure");
        }
        else { nested_scopes(item, app, reservation, candidate, depth + 1); }
    }!!;
}
fn void capacity()
{
    gpui::App app; app.init()!!; Values values; values.init(&app)!!;
    Reservation[gpui::LIMIT] reservations;
    foreach (&reservation : reservations) *reservation = values.reserve()!!;
    check(@fault_is(values.reserve(), ownership::CAPACITY), "Reserved slots consume bounded object capacity");
    Item first = values.insert(&reservations[0], {1})!!;
    Item[192] retained;
    foreach (&item : retained) *item = first.clone()!!;
    Value candidate = {99};
    check(@fault_is(construct_empty(&reservations[1], &candidate), ownership::CAPACITY) && candidate.number == 99 && reservations[1].id()!!.slot,
        "Full lease table rejects construction pin before changing reserved state");
    Item second = values.insert(&reservations[1], {2})!!;
    check(second.id(&app)!!.slot && @fault_is(second.read(&app), ownership::CAPACITY), "Insertion requires no extra lease; scoped read still requires its pin");
    foreach (&item : retained) item.release()!!;
    check(second.read(&app)!!.number == 2, "Inserted value is readable after scope-pin capacity returns");
    nested_scopes(first, &app, &reservations[2], &candidate, 1);
    check(!app.active_scopes, "Failed construction and nested scopes leave no access pins");
    Item third = construct_empty(&reservations[2], &candidate)!!;
    check(!candidate.number && third.read(&app)!!.number == 99, "Construction succeeds after capacity returns");
    first.release()!!; second.release()!!; third.release()!!;
    foreach (&reservation : reservations) reservation.cancel()!!;
    check(!app.live_entities, "Inserted and cancelled reservations all retire exactly once");
    values.close()!!; app.close()!!;
}
struct Node { uint value; entity::WeakEntity{Node} self; }
fn void cyclic_identity()
{
    gpui::App app; app.init()!!; entity::Store{Node} nodes; nodes.init(&app)!!;
    entity::Reservation{Node} reservation = nodes.reserve()!!;
    Node candidate = {.value = 12};
    entity::Entity{Node} node = reservation.@construct(&candidate; entity::Construction{Node} context)
    {
        candidate.self = context.weak_entity()!!;
    }!!;
    Node value = node.read(&app)!!; entity::Entity{Node} from_self = value.self.upgrade()!!;
    check(node.id(&app)!!.equals(from_self.id(&app)!!) && from_self.read(&app)!!.value == 12,
        "Typed weak self identity can be built before state insertion without owning cycle");
    from_self.release()!!; node.release()!!;
    check(@fault_is(value.self.upgrade(), ownership::STALE_HANDLE), "Weak self reference does not keep constructed entity alive");
    nodes.close()!!; app.close()!!;
}
fn void provenance()
{
    gpui::App app; app.init()!!; Resources first; first.init(&app)!!; Resources second; second.init(&app)!!;
    OwnedReservation reservation = first.reserve()!!; Resource candidate = make(3);
    check(@fault_is(second.insert_adopt(&reservation, &candidate), gpui::WRONG_APP) && candidate.owned && reservation.id()!!.slot,
        "Foreign store insertion preserves reservation and owned candidate");
    check(@fault_is(first.insert_adopt(&reservation, null), gpui::INVALID_ENTITY_STATE) && reservation.id()!!.slot,
        "Null candidate rejects without consuming identity");
    uint thread = app.thread; app.thread++;
    check(@fault_is(first.insert_adopt(&reservation, &candidate), gpui::WRONG_THREAD) && candidate.owned, "Wrong thread preserves source"); app.thread = thread;
    Resource installed = make(4); OwnedItem item = first.adopt(&installed)!!;
    item.@read(&app; entity::Context{Resource} context)
    {
        Resource* payload = &entity::scoped_data{Resource}(context)!!.value;
        check(@fault_is(first.insert_adopt(&reservation, payload), gpui::BORROW_CONFLICT) && payload.owned,
            "Reserved insertion cannot copy-adopt installed resource state");
    }!!;
    OwnedItem ready = first.insert_adopt(&reservation, &candidate)!!;
    item.release()!!; ready.release()!!; first.close()!!; second.close()!!; app.close()!!;
    check(!owned, "Provenance rejection leaves all resource owners accountable");
}
fn void run()
{
    values(); cancellation_and_failure(); capacity(); cyclic_identity(); provenance();
    io::printn("Reservation checks passed: stable typed identity, checked construction scopes, explicit value/owned insertion and cancel, unfinished/cancelled rejection, fault/capacity rollback, weak self references and release-watch lifetime");
}
