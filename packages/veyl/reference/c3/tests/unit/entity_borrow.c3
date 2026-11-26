// V183: scoped notifying mutable borrows. CPU ownership/effect tests only.
module entity_borrow_checks;
import gpui @public, gpui::entity @public, gpui::app_context @public;
import gpui::globals, gpui::emission, gpui::event_subscription, gpui::event_values;
import gpui::deferred_app, gpui::deferred_values, gpui::future, ownership, platform, std::io, libc;
import ui::view, ui::views, ui::windows, ui::elements;
alias entity = module gpui::entity;
alias facade = module gpui::app_context;
struct Value { uint number; }
struct Setting { uint number; }
struct Stamp { uint number; }
struct Resource { uint number; bool live; }
alias Store = entity::Store{Value};
alias Entity = entity::Entity{Value};
alias Context = entity::Context{Value};
alias Borrow = entity::MutableBorrow{Value};
alias ResourceStore = entity::Store{Resource};
alias ResourceEntity = entity::Entity{Resource};
alias ResourceBorrow = entity::MutableBorrow{Resource};
excuse { EXPECTED_EXIT }
uint bodies, origin_evaluations, target_evaluations, log_count, clones, drops;
uint[128] log;
uint[8] strong;
ResourceBorrow cleanup_view;
bool probe_drop;

fn void check(bool valid, String message)
{
    if (!valid) { io::eprintfn("MUTABLE BORROW CHECK FAILED: %s", message); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch error = #expression) return error == expected;
    return false;
}
fn Resource make(uint number) { strong[number]++; return {number, true}; }
fn void Resource.dispose(&self)
{
    if (!self.live) return;
    if (probe_drop)
    { check(@fault_is(cleanup_view.take_state(), gpui::GLOBAL_BUSY), "Resource cleanup cannot reenter silent mutation"); }
    check(strong[self.number] > 0, "Every resource has one explicit owner per clone");
    strong[self.number]--; drops++; *self = {};
}
fn Resource? Resource.clone(&self)
{
    check(self.live, "Explicit resource clone sees live state");
    clones++; return make(self.number);
}
fn uint owners(Entity value)
{
    uint slot = value.pin.registry.leases[value.pin.lease - 1].slot;
    return value.pin.registry.slots[slot].strong;
}
fn ulong revision(Entity value, gpui::App* app)
{
    ulong result;
    value.@read(app; Context context) { result = context.revision()!!; }!!;
    return result;
}
fn gpui::App* counted(gpui::App* app) { origin_evaluations++; return app; }
fn Entity counted_target(Entity value) { target_evaluations++; return value; }
fn void invalidated(void* state, gpui::ChangeKind kind, gpui::EntityId id, typeid global_type)
{
    (void)id; (void)global_type;
    if (kind == gpui::ChangeKind.ENTITY) { uint* count = state; (*count)++; }
}
fn void? leave_borrow(gpui::App* app, Entity target, Borrow* saved, bool fail)
{
    facade::@as_mut{Value}(app, target; Borrow value)
    {
        *saved = value;
        value.set({7})!;
        defer value.set({9})!!;
        if (fail) return EXPECTED_EXIT~;
        return;
    }!;
}
struct Delivery { Entity observed; uint code; bool again; }
fn void no_drop(void* state) { (void)state; }
fn void? delivered(void* state, gpui::App* app)
{
    Delivery* delivery = state;
    check(owners(delivery.observed) == 1, "Borrow pin is gone before observer delivery");
    (void)delivery.observed.read(app)!;
    log[log_count++] = delivery.code;
    if (delivery.again)
    {
        delivery.again = false;
        delivery.observed.@as_mut(app; Borrow value) { value.set({value.read()!.number + 1})!; }!;
    }
}
fn gpui::Subscription observe(gpui::App* app, Delivery* delivery)
{
    gpui::EntityId id = delivery.observed.id(app)!!;
    return gpui::subscribe(app, id, id, delivery, &delivered, &no_drop)!!;
}
fn void values_and_exits()
{
    gpui::App app; app.init()!!; Store store; store.init(&app)!!;
    Entity target = store.new({1})!!;
    uint invalidations = 0;
    app.window_sinks[0] = {&invalidations, &invalidated};
    Delivery delivery = {target, 11, true}; gpui::Subscription subscription = observe(&app, &delivery);
    check(app.flush()!! == 0, "Subscription activation is internal and precedes borrow assertions");
    app.dirty = false; log_count = 0; Borrow saved;
    target.@as_mut(&app; Borrow value)
    {
        saved = value;
        check(value.app()!! == &app && !value.revision()!! && owners(target) == 2, "Borrow has checked App and one scope pin");
        check(!app.effect_count && !app.pending_count && app.reserved_notifications == 1 && !app.dirty,
            "Entry holds authority without publishing notification or dirty state");
        check(value.read()!!.number == 1 && @fault_is(app.flush(), gpui::BORROW_CONFLICT), "Unchanged borrow still excludes delivery");
        Entity copy = value.entity()!!; copy.release()!!;
        entity::WeakEntity{Value} weak = value.weak_entity()!!; copy = weak.upgrade()!!; copy.release()!!;
        value = {}; // Caller view cannot erase the macro's cleanup authority.
    }!!;
    check(revision(target, &app) == 1 && app.pending_count == 1 && !app.reserved_notifications && owners(target) == 1 && app.dirty && invalidations == 1,
        "Unchanged borrow notifies exactly once and releases scope/pin");
    check(@fault_is(saved.read(), gpui::STALE_CONTEXT), "Saved borrow expires before use of its copied pin");
    check(app.flush()!! == 1 && log_count == 1 && app.pending_count == 1 && revision(target, &app) == 2,
        "Observer can reborrow after unlock; resulting notify waits next wave");
    check(app.flush()!! == 1 && log_count == 2 && !app.effect_count, "Next observer wave is delivered explicitly");
    subscription.cancel()!!;
    target.@as_mut(&app; Borrow value)
    {
        ulong before = value.revision()!!;
        value.set({3})!!; value.set({4})!!;
        check(value.revision()!! == before && !app.effect_count, "Multiple edits stay silent until exit");
    }!!;
    check(revision(target, &app) == 3 && target.read(&app)!!.number == 4, "Multiple edits produce one revision increment");
    (void)app.flush()!!;
    check(@fault_is(leave_borrow(&app, target, &saved, true), EXPECTED_EXIT) && target.read(&app)!!.number == 9 &&
        revision(target, &app) == 4 && !app.active_scopes && !app.reserved_notifications, "Fault runs body defer before exactly one cleanup notify");
    (void)app.flush()!!;
    leave_borrow(&app, target, &saved, false)!!;
    check(target.read(&app)!!.number == 9 && revision(target, &app) == 5 && app.pending_count == 1,
        "Nonlocal normal return also runs body defer and cleanup");
    check(@fault_is(saved.app(), gpui::STALE_CONTEXT), "Normal-return view expires");
    (void)app.flush()!!;
    target.@update(&app; Context context) { context.set({10})!!; context.set({11})!!; }!!;
    check(revision(target, &app) == 7, "Ordinary Context retains per-set notification semantics");
    target.release()!!; store.close()!!; app.close()!!;
}
fn void resources()
{
    strong = {}; clones = drops = 0;
    gpui::App app; app.init()!!; ResourceStore store; store.init(&app)!!;
    Resource source = make(1); ResourceEntity target = store.adopt(&source)!!;
    ResourceBorrow saved;
    target.@as_mut(&app; ResourceBorrow value)
    {
        saved = value; cleanup_view = value;
        Resource copied = value.clone_owned()!!; copied.dispose();
        check(clones == 1 && strong[1] == 1, "Resource clone is explicit and independently cleaned");
        Resource* aliased_state = &entity::borrow_data{Resource}(value)!!.value;
        check(@fault_is(value.adopt(aliased_state), gpui::BORROW_CONFLICT) && strong[1] == 1 &&
            @fault_is(value.adopt(null), gpui::INVALID_ENTITY_STATE), "Silent adopt rejects aliases/null before transfer");
        source = make(2); probe_drop = true; value.adopt(&source)!!; probe_drop = false;
        check(!source.live && !strong[1] && strong[2] == 1, "Silent adopt transfers new owner and disposes old once");
        Resource taken = value.take_state()!!;
        source = make(3); value.adopt(&source)!!; taken.dispose();
        check(!value.revision()!! && !app.effect_count && strong[3] == 1, "Resource edits do not spend more notification capacity");
    }!!;
    check(app.pending_count == 1 && @fault_is(saved.take_state(), gpui::STALE_CONTEXT), "Resource view expires with one notification");
    (void)app.flush()!!;
    entity::WeakEntity{Resource} weak = target.downgrade()!!;
    target.@as_mut(&app; ResourceBorrow value)
    {
        target.release()!!;
        ResourceEntity live = weak.upgrade()!!; live.release()!!;
        check(strong[3] == 1 && value.revision()!! == 1, "Borrow pin retains state after caller releases final owner");
        saved = value;
    }!!;
    check(!strong[3] && drops == 4 && !app.live_entities && @fault_is(weak.upgrade(), ownership::STALE_HANDLE),
        "Final scope pin retires resource independently after borrow notification");
    check(@fault_is(saved.app(), gpui::STALE_CONTEXT), "Retired resource view fails on scope before payload access");
    store.close()!!; app.close()!!;
}
fn void emit(Entity source, gpui::App* app, uint number)
{
    source.@update(app; Context context) { gpui::emission::emit{Value, Stamp}(context, {number})!!; }!!;
}
fn void? event_received(entity::WeakEntity{Value} source, gpui::event_values::View{Stamp} event, Context target)
{ (void)source; (void)target; log[log_count++] = event.read()!.number; }
fn void nested_order()
{
    gpui::App app; app.init()!!; Store store; store.init(&app)!!;
    Entity outer = store.new({})!!; Entity inner = store.new({})!!;
    Entity emitter = store.new({})!!; Entity target = store.new({})!!;
    Delivery a = {outer, 1, false}; Delivery b = {inner, 2, false};
    gpui::Subscription first = observe(&app, &a); gpui::Subscription second = observe(&app, &b);
    gpui::Subscription event = gpui::event_subscription::subscribe{Value, Stamp, Value}(&app, emitter, target, &event_received)!!;
    log_count = 0;
    outer.@as_mut(&app; Borrow value)
    {
        emit(emitter, &app, 20);
        defer emit(emitter, &app, 30);
        inner.@as_mut(&app; Borrow nested)
        {
            check(app.reserved_notifications == 2, "Nested distinct borrows hold independent queue authority");
            nested.set({2})!!;
        }!!;
        value.set({1})!!;
    }!!;
    check(app.flush()!! == 4 && log_count == 4 && log[0] == 20 && log[1] == 2 && log[2] == 30 && log[3] == 1,
        "Fresh notifications append at exit after inner effects and body defers");
    first.cancel()!!; second.cancel()!!; event.cancel()!!;
    outer.release()!!; inner.release()!!; emitter.release()!!; target.release()!!; store.close()!!; app.close()!!;
}
fn void pending_pressure()
{
    gpui::App app; app.init()!!; Store store; store.init(&app)!!; Store others; others.init(&app)!!;
    Entity target = store.new({})!!; Entity nested = store.new({})!!; Entity[gpui::LIMIT] values;
    foreach (&value : values) *value = others.new({})!!;
    target.@as_mut(&app; Borrow value)
    {
        value.set({8})!!;
        for (uint i = 0; i < gpui::LIMIT - 1; i++) values[i].@update(&app; Context context) { context.notify()!!; }!!;
        values[gpui::LIMIT - 1].@update(&app; Context context)
        { check(@fault_is(context.set({99}), gpui::CAPACITY) && !context.revision()!!, "Other entity cannot spend held final pending slot"); }!!;
    }!!;
    check(app.pending_count == gpui::LIMIT && revision(target, &app) == 1, "Post-edit cleanup publishes held 64th notification");
    bodies = 0;
    check(@fault_is(nested.@as_mut(&app; Borrow value) { bodies++; }, gpui::CAPACITY) && !bodies,
        "Fresh target rejects full pending queue before body");
    ResourceStore resources; resources.init(&app)!!;
    Resource initial = make(1); ResourceEntity resource = resources.adopt(&initial)!!;
    Resource replacement = make(2);
    check(@fault_is(resource.@as_mut(&app; ResourceBorrow value) { bodies++; value.adopt(&replacement)!!; }, gpui::CAPACITY) &&
        !bodies && replacement.live && strong[1] == 1 && strong[2] == 1,
        "Failed borrow admission preserves resource source before transfer");
    replacement.dispose(); resource.release()!!; resources.close()!!;
    target.@as_mut(&app; Borrow value)
    { check(!app.reserved_notifications, "Already queued target needs no new capacity at full queue"); value.set({9})!!; }!!;
    check(app.pending_count == gpui::LIMIT && revision(target, &app) == 2, "Existing queued target deduplicates but increments once");
    (void)app.flush()!!;
    target.@as_mut(&app; Borrow value)
    {
        nested.@as_mut(&app; Borrow inner)
        {
            for (uint i = 0; i < gpui::LIMIT - 2; i++) values[i].@update(&app; Context context) { context.notify()!!; }!!;
            values[gpui::LIMIT - 2].@update(&app; Context context)
            { check(@fault_is(context.notify(), gpui::CAPACITY), "Two simultaneous holds both count against nested notifications"); }!!;
        }!!;
    }!!;
    check(app.pending_count == gpui::LIMIT && !app.reserved_notifications, "Both nested reservations publish without cleanup failure");
    foreach (&value : values) value.release()!!;
    target.release()!!; nested.release()!!; others.close()!!; store.close()!!; app.close()!!;
}
fn void? deferred_noop(gpui::deferred_values::View{uint} value, gpui::App* app) { (void)value; (void)app; }
fn gpui::TaskPoll? poll_noop(gpui::future::Context{uint, uint} value) { value.complete(1)!; return gpui::TaskPoll.READY; }
fn void effect_pressure()
{
    gpui::App app; app.init()!!; Store store; store.init(&app)!!;
    Entity target = store.new({})!!; Entity emitter = store.new({})!!;
    gpui::globals::set{Setting}(&app, {1})!!; (void)app.flush()!!;
    // White-box pressure: no claim that these synthetic counts are a valid
    // published queue. Restore them before exit/flush and inspect only admission.
    app.effect_count = gpui::EFFECT_LIMIT; bodies = 0;
    check(@fault_is(target.@as_mut(&app; Borrow value) { bodies++; }, gpui::CAPACITY) && !bodies &&
        !app.reserved_notifications && !revision(target, &app), "Effect exhaustion rejects before body/revision/hold");
    app.effect_count = 0;
    target.@as_mut(&app; Borrow value)
    {
        value.set({8})!!; app.effect_count = gpui::EFFECT_LIMIT - 1;
        check(@fault_is(gpui::effect_room(&app), gpui::CAPACITY), "Held notification consumes final effect authority");
        check(@fault_is(gpui::globals::set{Setting}(&app, {2}), gpui::CAPACITY) &&
            @fault_is(app.clear_globals(), gpui::CAPACITY), "Single and bulk global producers count holds");
        check(@fault_is(gpui::deferred_app::schedule{uint}(&app, 1, &deferred_noop), gpui::CAPACITY), "Deferred producer counts hold");
        check(@fault_is(gpui::future::spawn{uint, uint}(&app, 1, &poll_noop), gpui::CAPACITY), "Task producer counts hold before ownership publication");
        emitter.@update(&app; Context context)
        { check(@fault_is(gpui::emission::emit{Value, Stamp}(context, {1}), gpui::CAPACITY), "Event producer counts hold"); }!!;
        check(!app.pending_events_count && !app.pending_deferred_count && !app.pending_tasks_count &&
            gpui::globals::get{Setting}(&app)!!.number == 1, "Rejected producers preserve payload/global queues");
        app.effect_count = 0;
    }!!;
    check(app.effect_count == 1 && target.read(&app)!!.number == 8, "Held capacity publishes after all post-edit rejected producers");
    (void)app.flush()!!; target.release()!!; emitter.release()!!; store.close()!!; app.close()!!;
}
fn void guards_and_origins()
{
    gpui::App app; app.init()!!; Store store; store.init(&app)!!;
    Entity target = store.new({1})!!; Entity other = store.new({})!!; Borrow saved;
    origin_evaluations = target_evaluations = 0;
    facade::@as_mut{Value}(counted(&app), counted_target(target); Borrow value) { saved = value; value.set({2})!!; }!!;
    check(origin_evaluations == 1 && target_evaluations == 1, "Common facade evaluates origin and target once");
    (void)app.flush()!!;
    other.@read(&app; Context origin)
    {
        facade::@as_mut{Value}(origin, target; Borrow value) { value.set({3})!!; }!!;
        check(@fault_is(facade::@as_mut{Value}(origin, other; Borrow value) { bodies++; }, gpui::BORROW_CONFLICT), "Reader excludes conflicting notifying borrow");
    }!!;
    gpui::globals::set{Setting}(&app, {})!!;
    gpui::globals::@read{Setting}(&app; gpui::globals::Context{Setting} origin)
    { facade::@as_mut{Value}(origin, target; Borrow value) { value.set({4})!!; }!!; }!!;
    entity::Reservation{Value} reserved = store.reserve()!!; Value source = {};
    Entity built = reserved.@construct(&source; entity::Construction{Value} origin)
    {
        Entity unfinished = origin.entity()!!;
        check(@fault_is(unfinished.@as_mut(&app; Borrow value) { bodies++; }, gpui::ENTITY_UNINITIALIZED), "Unfinished self identity cannot be mutably borrowed");
        unfinished.release()!!;
        facade::@as_mut{Value}(origin, target; Borrow value) { value.set({5})!!; }!!;
    }!!;
    check(target.read(&app)!!.number == 5 && !app.reserved_notifications, "Entity/global/construction checked origins share facade");
    built.release()!!;
    check(@fault_is(facade::@as_mut{Value}(saved, target; Borrow value) { bodies++; }, gpui::STALE_CONTEXT), "Expired borrow cannot serve as facade origin");
    target.@as_mut(&app; Borrow value)
    {
        check(@fault_is(target.read(&app), gpui::BORROW_CONFLICT) &&
            @fault_is(target.@as_mut(&app; Borrow nested) { bodies++; }, gpui::BORROW_CONFLICT), "Exclusive borrow rejects readers and nested target borrow");
        check(@fault_is(app.discard_events(), gpui::BORROW_CONFLICT) && @fault_is(app.close(), ownership::OWNERS_REMAIN), "Queue drains/App close cannot revoke notification authority");
        check(@fault_is(store.close(), ownership::OWNERS_REMAIN), "Store cannot close while borrow pin is live");
        facade::@as_mut{Value}(value, other; Borrow nested) { nested.set({2})!!; }!!;
        uint original_thread = app.thread; app.thread++;
        check(@fault_is(value.read(), gpui::WRONG_THREAD), "Borrow view rechecks thread on every use"); app.thread = original_thread;
        app.global_mutating = true;
        check(@fault_is(value.set({88}), gpui::GLOBAL_BUSY), "Silent writes recheck global mutation guard");
        app.global_mutating = false;
    }!!;
    (void)app.flush()!!;
    app.global_mutating = true; bodies = 0;
    check(@fault_is(target.@as_mut(&app; Borrow value) { bodies++; }, gpui::GLOBAL_BUSY) && !bodies, "Admission rejects global mutation");
    app.global_mutating = false;
    uint thread = app.thread; app.thread++;
    check(@fault_is(target.@as_mut(&app; Borrow value) { bodies++; }, gpui::WRONG_THREAD), "Wrong thread is checked in every build mode"); app.thread = thread;
    gpui::App moved = app;
    check(@fault_is(facade::@as_mut{Value}(&moved, target; Borrow value) { bodies++; }, gpui::APP_MOVED), "Moved App origin rejects");
    Store moved_store = store; Entity wrong_store = {&moved_store, target.pin};
    check(@fault_is(wrong_store.@as_mut(&app; Borrow value) { bodies++; }, gpui::STORE_MOVED), "Moved Store rejects");
    gpui::App foreign; foreign.init()!!;
    check(@fault_is(facade::@as_mut{Value}(&foreign, target; Borrow value) { bodies++; }, gpui::WRONG_APP), "Cross-App target rejects before body"); foreign.close()!!;
    gpui::ScopeToken[gpui::LIMIT] scopes;
    foreach (&scope : scopes) *scope = gpui::begin_scope(&app, {}, false)!!;
    check(@fault_is(target.@as_mut(&app; Borrow value) { bodies++; }, gpui::CAPACITY) && !app.reserved_notifications && owners(target) == 1,
        "Scope exhaustion cleans temporary pin and keeps reservation absent");
    foreach (scope : scopes) gpui::end_scope(scope);
    // Two entity leases already live; exhaust remaining 254 in this registry.
    Entity[254] retained; foreach (&value : retained) *value = target.clone()!!;
    check(@fault_is(target.@as_mut(&app; Borrow value) { bodies++; }, ownership::CAPACITY) && !app.active_scopes && !app.reserved_notifications,
        "Pin exhaustion fails before view/hold publication");
    foreach (&value : retained) value.release()!!;
    target.@update(&app; Context context) { entity::scoped_data{Value}(context)!!.revision = ulong::max - 1; }!!;
    target.@as_mut(&app; Borrow value) { value.set({6})!!; }!!;
    check(revision(target, &app) == ulong::max, "Reserved revision advances max-1 exactly once");
    (void)app.flush()!!; app.dirty = false;
    check(@fault_is(target.@as_mut(&app; Borrow value) { bodies++; }, gpui::GENERATION_EXHAUSTED) &&
        !app.effect_count && !app.dirty && !app.reserved_notifications && !bodies, "Exhausted revision rejects without body/effect/dirty change");
    Entity stale = other; other.release()!!;
    check(@fault_is(stale.@as_mut(&app; Borrow value) { bodies++; }, ownership::STALE_HANDLE), "Released owner alias cannot borrow");
    target.release()!!; store.close()!!; app.close()!!;
}
fn void? render_value(Context value, ui::elements::ComposeContext builder) { (void)value; (void)builder; }
fn void window_origin()
{
    gpui::App app; app.init()!!; Store store; store.init(&app)!!;
    Entity model = store.new({1})!!;
    ui::view::View{Value} root = ui::view::clone_entity{Value}(&app, model, &render_value)!!;
    ui::views::Registry erased; erased.init(&app)!!;
    ui::windows::Registry windows; windows.init(&app)!!;
    ui::views::AnyView prepared = ui::view::erase_clone{Value}(&erased, root)!!;
    ui::windows::AnyWindowHandle handle = windows.create(&prepared)!!;
    ui::windows::Context saved;
    handle.@update(&app; ui::windows::Context origin)
    {
        saved = origin;
        facade::@as_mut{Value}(origin, model; Borrow value) { value.set({17})!!; }!!;
    }!!;
    bodies = 0;
    check(model.read(&app)!!.number == 17 && revision(model, &app) == 1 &&
        @fault_is(facade::@as_mut{Value}(saved, model; Borrow value) { bodies++; }, ui::windows::STALE_WINDOW_SCOPE) && !bodies,
        "Retained window origin admits live borrow and rejects expired origin before body");
    handle.remove()!!; windows.close()!!; root.release()!!; erased.close()!!;
    model.release()!!; store.close()!!; app.close()!!;
}
fn void run()
{
    values_and_exits(); resources(); nested_order(); pending_pressure(); effect_pressure(); guards_and_origins(); window_origin();
    io::printn("Mutable borrow checks passed: reserved exit notify, silent values/resources, body defer/fault/return ordering, nested capacity, provenance and explicit lifetime cleanup");
}
