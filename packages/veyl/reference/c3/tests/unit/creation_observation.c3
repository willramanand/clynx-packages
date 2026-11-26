// V186: high-level creation effects; no native window/presentation qualification.
module creation_observation_checks;
import gpui @public, gpui::entity @public, gpui::app_context @public, gpui::creation @public, gpui::creation_observation @public;
import gpui::emission, gpui::event_values, gpui::event_subscription, ownership, std::io, libc;
import ui, ui::windows @public, ui::visual_context @public, ui::views @public, ui::view @public, ui::elements @public;
alias entity = module gpui::entity;
alias facade = module gpui::app_context;
alias created = module gpui::creation_observation;
alias windows = module ui::windows;
alias visual = module ui::visual_context;
struct Model { uint number; }
struct Owned { uint number; bool live; }
struct Root { uint number; }
struct Stamp { uint number; }
alias Store = entity::Store{Model};
alias Entity = entity::Entity{Model};
alias Context = entity::Context{Model};
alias Construction = entity::Construction{Model};
alias Event = gpui::creation::Context;
alias OwnedStore = entity::Store{Owned};
alias OwnedEntity = entity::Entity{Owned};
excuse { EXPECTED_FAILURE }
uint calls, late_calls, mode, bodies, drops, live_owned, log_count;
uint[256] log;
gpui::Subscription first_subscription, second_subscription, late_subscription, stale_subscription;
Context saved_model;
Event saved_event;
windows::Context saved_window;
Entity retained, render_reference;
Store* callback_store;
bool child_once;
fn void check(bool valid, String message)
{
    if (!valid) { io::eprintfn("CREATION OBSERVER CHECK FAILED: %s", message); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch error = #expression) return error == expected;
    return false;
}
fn Owned make_owned(uint number) { live_owned++; return {number, true}; }
fn void Owned.dispose(&self)
{ if (self.live) { check(live_owned > 0, "Owned state cleaned once"); live_owned--; drops++; } *self = {}; }
fn uint queued(gpui::App* app) => app.creations ? app.creations.queued : 0;
fn void? late(Context model, Event event)
{
    (void)event.app()!; late_calls++; log[log_count++] = 200 + model.read()!.number;
}
fn void? steady(Context model, Event event)
{ (void)event.app()!; log[log_count++] = 400 + model.read()!.number; }
fn void? second(Context model, Event event)
{
    calls++; log[log_count++] = 300 + model.read()!.number;
    if (mode == 4)
    {
        check(@fault_is(saved_event.window(), gpui::STALE_CONTEXT), "Previous callback view checks expired model before window pointer");
        log[log_count++] = event.has_window()! ? 1 : 0;
    }
}
fn void? primary(Context model, Event event)
{
    gpui::App* app = event.app()!;
    check(app == model.app()!, "Creation and model contexts have one checked App");
    uint number = model.read()!.number;
    calls++; log[log_count++] = 100 + number;
    saved_model = model; saved_event = event;
    check(@fault_is(app.flush(), gpui::REENTRANT_FLUSH) && @fault_is(app.discard_created(), gpui::REENTRANT_FLUSH),
        "Creation callback cannot recursively drain its batches");
    if (mode == 1 && number == 1)
    {
        second_subscription.cancel()!;
        late_subscription = created::observe_new{Model}(app, &late)!;
        stale_subscription.cancel()!;
        return EXPECTED_FAILURE~;
    }
    if (mode == 2) retained = model.entity()!;
    if (mode == 5)
    {
        first_subscription.cancel()!;
        late_subscription = created::observe_new{Model}(app, &late)!;
    }
    if (mode == 3 && !child_once)
    {
        child_once = true;
        Entity child = facade::new{Model}(app, callback_store, {9})!;
        child.release()!;
    }
    if (mode == 4)
    {
        log[log_count++] = event.has_window()! ? 1 : 0;
        if (event.has_window()!)
        {
            windows::Context window = event.window()!; saved_window = window;
            window.remove_window()!;
        }
    }
}
fn void reset()
{
    calls = late_calls = mode = bodies = log_count = 0;
    saved_model = {}; saved_event = {}; saved_window = {}; retained = {};
    first_subscription = {}; second_subscription = {}; late_subscription = {}; stale_subscription = {};
    child_once = false; callback_store = null;
}
fn void storage_boundary_and_lifetime()
{
    reset(); gpui::App app; app.init()!!; Store store; store.init(&app)!!;
    Entity raw = store.new({10})!!;
    Model source = {11}; Entity adopted = store.adopt(&source)!!;
    entity::Reservation{Model} reservation = store.reserve()!!;
    Entity inserted = facade::insert_entity{Model}(&app, &store, &reservation, {12})!!;
    check(!queued(&app) && !app.effect_count, "Raw storage/adopt and reserved insertion emit no Created");
    raw.release()!!; adopted.release()!!; inserted.release()!!;
    Entity value = facade::new{Model}(&app, &store, {1})!!;
    check(queued(&app) == 1 && !calls, "High-level new queues even with zero observers");
    entity::WeakEntity{Model} weak = value.downgrade()!!;
    gpui::ReleaseWatch watch = value.watch_release(&app)!!;
    value.release()!!;
    Entity alive = weak.upgrade()!!; alive.release()!!;
    check(!watch.status()!!.released && @fault_is(store.close(), ownership::OWNERS_REMAIN), "Queue lease retains new entity after caller release");
    first_subscription = created::observe_new{Model}(&app, &primary)!!;
    check(app.flush()!! == 1 && calls == 1 && log[0] == 101 && !queued(&app), "Late observer receives already queued creation");
    check(watch.status()!!.released && @fault_is(weak.upgrade(), ownership::STALE_HANDLE), "Final queued pin retires only after delivery");
    check(@fault_is(saved_model.read(), gpui::STALE_CONTEXT) && @fault_is(saved_event.app(), gpui::STALE_CONTEXT), "Model/creation callback views expire");
    watch.cancel()!!;
    mode = 2;
    value = facade::new{Model}(&app, &store, {2})!!; weak = value.downgrade()!!; value.release()!!;
    check(app.flush()!! == 1 && retained.store && retained.read(&app)!!.number == 2, "Explicit observer clone can retain entity after queue drain");
    retained.release()!!; check(@fault_is(weak.upgrade(), ownership::STALE_HANDLE), "Retained clone expires after explicit release");
    first_subscription.cancel()!!; store.close()!!; app.close()!!;
}
fn void listener_order_and_next_wave()
{
    reset(); gpui::App app; app.init()!!; Store store; store.init(&app)!!;
    first_subscription = created::observe_new{Model}(&app, &primary)!!;
    second_subscription = created::observe_new{Model}(&app, &second)!!; stale_subscription = second_subscription;
    gpui::Subscription third = created::observe_new{Model}(&app, &steady)!!;
    Entity a = facade::new{Model}(&app, &store, {1})!!; Entity b = facade::new{Model}(&app, &store, {2})!!;
    mode = 1;
    check(@fault_is(app.flush(), EXPECTED_FAILURE) && log_count == 5 && log[0] == 101 && log[1] == 401 &&
        log[2] == 102 && log[3] == 402 && log[4] == 202,
        "Per-packet snapshot skips replacement in A, accepts it for B, continues after first fault");
    check(!queued(&app) && !app.flushing && !app.active_scopes, "Fault delivery closes all guards and packet owners");
    first_subscription.cancel()!!; late_subscription.cancel()!!; third.cancel()!!;
    a.release()!!; b.release()!!;
    reset(); mode = 5;
    first_subscription = created::observe_new{Model}(&app, &primary)!!;
    a = facade::new{Model}(&app, &store, {1})!!; b = facade::new{Model}(&app, &store, {2})!!;
    check(app.flush()!! == 2 && calls == 1 && late_calls == 1 && log[0] == 101 && log[1] == 202,
        "Self-cancellation waits until callback exit and replacement joins next packet");
    late_subscription.cancel()!!; a.release()!!; b.release()!!;
    reset(); first_subscription = created::observe_new{Model}(&app, &primary)!!;
    callback_store = &store; mode = 3;
    a = facade::new{Model}(&app, &store, {3})!!; a.release()!!;
    check(app.flush()!! == 1 && calls == 1 && queued(&app) == 1, "Callback-created entity queues next explicit wave");
    check(app.flush()!! == 1 && calls == 2 && !queued(&app), "Next-wave queue pin survives callback caller release");
    first_subscription.cancel()!!; store.close()!!; app.close()!!;
}
fn void? owned_seen(entity::Context{Owned} model, Event event)
{
    check(!event.has_window()!, "App-only creation has no associated window");
    check(@fault_is(event.window(), windows::NO_CREATION_WINDOW), "Absent window is explicit");
    Owned taken = model.take_state()!; taken.dispose();
}
fn void owned_and_discard()
{
    reset(); drops = live_owned = 0;
    gpui::App app; app.init()!!; OwnedStore store; store.init(&app)!!;
    Owned source = make_owned(1); OwnedEntity value = facade::adopt{Owned}(&app, &store, &source)!!;
    check(!source.live && live_owned == 1 && queued(&app) == 1, "High-level adopt transfers state once and owns creation pin");
    value.release()!!; app.discard_created()!!;
    check(!live_owned && drops == 1 && !queued(&app) && !calls, "Discard drops creation owners without callbacks");
    source = make_owned(2); value = facade::adopt{Owned}(&app, &store, &source)!!; value.release()!!;
    gpui::Subscription observer = created::observe_new{Owned}(&app, &owned_seen)!!;
    check(app.flush()!! == 1 && !live_owned && drops == 2 && !app.active_scopes, "Observer resource take is explicit and scoped");
    (void)app.flush()!!; observer.cancel()!!; store.close()!!; app.close()!!;
}
fn void emit(Entity emitter, gpui::App* app, uint number)
{ emitter.@update(app; Context context) { gpui::emission::emit{Model, Stamp}(context, {number})!!; }!!; }
fn void? stamp_seen(entity::WeakEntity{Model} source, gpui::event_values::View{Stamp} event, Context model)
{ (void)source; (void)model; log[log_count++] = event.read()!.number; }
fn void nested_order()
{
    reset(); gpui::App app; app.init()!!; Store store; store.init(&app)!!;
    Entity emitter = store.new({})!!; Entity recipient = store.new({})!!;
    first_subscription = created::observe_new{Model}(&app, &primary)!!;
    gpui::Subscription event = gpui::event_subscription::subscribe{Model, Stamp, Model}(&app, emitter, recipient, &stamp_seen)!!;
    Model source = {1};
    Entity parent = facade::@new{Model}(&app, &store, &source; Construction construction)
    {
        check(app.reserved_creations == 1, "Parent owns queue/effect authority before builder");
        emit(emitter, &app, 20); defer emit(emitter, &app, 30);
        Entity child = facade::new{Model}(&app, &store, {2})!!; child.release()!!;
        check(construction.id()!!.value_type == Model, "Created constructor preserves self identity");
    }!!;
    check(app.flush()!! == 4 && log_count == 4 && log[0] == 20 && log[1] == 102 && log[2] == 30 && log[3] == 101,
        "Child Created and body-deferred event precede parent Created in mixed FIFO");
    first_subscription.cancel()!!; event.cancel()!!;
    parent.release()!!; emitter.release()!!; recipient.release()!!; store.close()!!; app.close()!!;
}
fn void? early_new(gpui::App* app, Store* store, Model* source, bool fail)
{
    (void)facade::@new{Model}(app, store, source; Construction construction)
    {
        (void)construction; bodies++; source.number = 7;
        if (fail) return EXPECTED_FAILURE~;
        return;
    }!;
}
fn void admission_and_rollback()
{
    reset(); gpui::App app; app.init()!!; Store store; store.init(&app)!!;
    Model source = {1};
    check(@fault_is(early_new(&app, &store, &source, true), EXPECTED_FAILURE) && source.number == 7 &&
        !queued(&app) && !app.reserved_creations && !app.live_entities, "Fault cancels stage and private reservation, preserves candidate edits");
    early_new(&app, &store, &source, false)!!;
    check(!queued(&app) && !app.effect_count && !app.live_entities, "Normal nonlocal return cancels uncommitted Created");
    Entity raw = store.new({})!!;
    Entity[254] pins; foreach (&pin : pins) *pin = raw.clone()!!;
    bodies = 0;
    check(@fault_is(facade::@new{Model}(&app, &store, &source; Construction construction) { bodies++; }, ownership::CAPACITY) &&
        !bodies && source.number == 7 && !queued(&app) && !app.reserved_creations && app.live_entities == 1,
        "Queue pin exhaustion rejects before builder/source transfer and balances holds");
    foreach (&pin : pins) pin.release()!!;
    raw.release()!!;
    entity::Reservation{Model} pending = store.reserve()!!;
    entity::CreationStage{Model} held = entity::prepare_creation{Model}(pending)!!;
    check(@fault_is(app.flush(), gpui::BORROW_CONFLICT) && @fault_is(app.discard_created(), gpui::BORROW_CONFLICT),
        "Private staged authority cannot be drained before builder scope begins");
    entity::cancel_creation{Model}(&held); pending.cancel()!!;
    app.discard_created()!!; store.close()!!; app.close()!!;
}
fn void queue_and_effect_pressure()
{
    reset(); gpui::App app; app.init()!!; Store store; store.init(&app)!!; OwnedStore resources; resources.init(&app)!!;
    Entity[64] full; foreach (&value : full) *value = facade::new{Model}(&app, &store, {})!!;
    Owned source = make_owned(4); bodies = 0;
    check(@fault_is(facade::@new{Owned}(&app, &resources, &source; entity::Construction{Owned} construction) { bodies++; }, gpui::CAPACITY) &&
        source.live && !bodies && queued(&app) == 64 && !app.reserved_creations, "Full creation queue preserves owned source before body");
    entity::Reservation{Owned} reservation = resources.reserve()!!;
    OwnedEntity inserted = facade::insert_adopt{Owned}(&app, &resources, &reservation, &source)!!;
    check(!source.live && queued(&app) == 64, "Reserved insert bypasses Created even at full creation capacity");
    inserted.release()!!;
    foreach (&value : full) value.release()!!;
    app.discard_created()!!;
    Entity guard = store.new({})!!;
    guard.@as_mut(&app; entity::MutableBorrow{Model} borrow)
    {
        borrow.set({8})!!;
        // White-box effect pressure only; restore before publishing valid queues.
        app.effect_count = gpui::EFFECT_LIMIT - 1;
        source = make_owned(5);
        check(@fault_is(facade::adopt{Owned}(&app, &resources, &source), gpui::CAPACITY) && source.live &&
            !queued(&app) && !app.reserved_creations && app.reserved_notifications == 1,
            "Creation producer cannot spend T150 held exit effect");
        app.effect_count = 0; source.dispose();
    }!!;
    (void)app.flush()!!;
    Model candidate = {2};
    Entity result = facade::@new{Model}(&app, &store, &candidate; Construction construction)
    {
        (void)construction;
        guard.@as_mut(&app; entity::MutableBorrow{Model} borrow)
        {
            check(app.reserved_creations == 1 && app.reserved_notifications == 1, "Creation and notify holds coexist");
            app.effect_count = gpui::EFFECT_LIMIT - 2;
            check(@fault_is(gpui::event_room(&app), gpui::CAPACITY), "All effect producers count both kinds of hold");
            app.effect_count = 0; borrow.set({9})!!;
        }!!;
    }!!;
    check(app.effect_count == 2 && app.effects[0].kind == gpui::EffectKind.ENTITY && app.effects[1].kind == gpui::EffectKind.CREATED,
        "No-fail notification and creation publication use independently held authority");
    app.discard_created()!!; (void)app.flush()!!;
    result.release()!!; guard.release()!!; resources.close()!!; store.close()!!; app.close()!!;
}
fn void observer_guards()
{
    reset(); gpui::App app; app.init()!!;
    check(@fault_is(created::observe_new{Model}(&app, null), gpui::INVALID_CALLBACK), "Null creation callback rejects before registration");
    gpui::Subscription[64] subscriptions;
    foreach (&subscription : subscriptions) *subscription = created::observe_new{Model}(&app, &primary)!!;
    ulong order = app.observer_order;
    check(@fault_is(created::observe_new{Model}(&app, &late), gpui::CAPACITY) && app.observer_order == order,
        "Shared observer capacity admission cannot publish a partial listener");
    foreach (&subscription : subscriptions) subscription.cancel()!!;
    app.observer_order = ulong::max;
    check(@fault_is(created::observe_new{Model}(&app, &primary), gpui::GENERATION_EXHAUSTED), "Observer order exhaustion is checked");
    app.observer_order = order;
    entity::Store{Root} roots; roots.init(&app)!!;
    entity::Entity{Root} root = facade::new{Root}(&app, &roots, {4})!!;
    first_subscription = created::observe_new{Model}(&app, &primary)!!;
    check(!app.flush()!! && !calls, "Creation type filter precedes typed owner cast");
    first_subscription.cancel()!!; root.release()!!; roots.close()!!;
    Store store; store.init(&app)!!;
    foreach (&slot : app.creations.slots) slot.generation = ulong::max;
    Model source = {7}; bodies = 0;
    check(@fault_is(facade::@new{Model}(&app, &store, &source; Construction construction) { bodies++; }, gpui::GENERATION_EXHAUSTED) &&
        !bodies && source.number == 7 && !queued(&app) && !app.reserved_creations && !app.live_entities,
        "White-box creation slot generation exhaustion preserves candidate and guards");
    foreach (&slot : app.creations.slots) slot.generation = 1;
    store.close()!!; app.close()!!;
    check(@fault_is(created::observe_new{Model}(&app, &primary), gpui::APP_CLOSED), "Closed App rejects typed registration");
}
struct WindowFixture
{
    gpui::App app; Store models; entity::Store{Root} roots; ui::views::Registry erased;
    windows::Registry* windows;
    ui::view::View{Root} va, vb;
    entity::Entity{Root} ra, rb;
    windows::AnyWindowHandle a, b;
}
fn void? render_root(entity::Context{Root} context, ui::elements::ComposeContext builder)
{
    (void)builder;
    if (render_reference.store) (void)render_reference.read(context.app()!)!;
}
fn void WindowFixture.init(&self)
{
    self.app.init()!!; self.models.init(&self.app)!!; self.roots.init(&self.app)!!; self.erased.init(&self.app)!!;
    self.windows = mem::new(windows::Registry); self.windows.init(&self.app)!!;
    self.ra = self.roots.new({1})!!; self.rb = self.roots.new({2})!!;
    self.va = ui::view::clone_entity{Root}(&self.app, self.ra, &render_root)!!;
    self.vb = ui::view::clone_entity{Root}(&self.app, self.rb, &render_root)!!;
    ui::views::AnyView prepared = ui::view::erase_clone{Root}(&self.erased, self.va)!!;
    self.a = self.windows.create(&prepared, {0,0,100,80})!!;
    prepared = ui::view::erase_clone{Root}(&self.erased, self.vb)!!;
    self.b = self.windows.create(&prepared, {0,0,100,80})!!;
}
fn void WindowFixture.close(&self)
{
    if (self.windows) { self.windows.remove_all()!!; self.windows.close()!!; mem::free(self.windows); self.windows = null; }
    self.app.discard_created()!!;
    self.va.release()!!; self.vb.release()!!; self.erased.close()!!;
    self.ra.release()!!; self.rb.release()!!; self.models.close()!!; self.roots.close()!!; self.app.close()!!;
}
windows::AnyWindowHandle expected_creation, expected_current;
fn void? window_seen(Context model, Event event)
{
    saved_event = event; saved_model = model;
    check(event.has_window()! == (expected_creation.registry != null), "Creation window is captured independently");
    if (expected_creation.registry)
    {
        windows::Context window = event.window()!; saved_window = window;
        check(window.handle.id.equals(expected_creation.id), "Observer gets original creation A, not later render B");
    }
    else { check(@fault_is(event.window(), windows::NO_CREATION_WINDOW), "Retired creation route has no replacement fallback"); }
    calls++;
}
fn void? root_seen(entity::Context{Root} model, Event event)
{
    check(model.read()!.number >= 40 && event.has_window()!, "Visual constructors queue typed creation with associated window");
    check(event.window()!.handle.id.equals(expected_creation.id), "Visual creation callback uses associated window");
    calls++;
}
fn void window_routes()
{
    reset(); WindowFixture* f = mem::new(WindowFixture); f.init();
    Entity value;
    f.a.@update(&f.app; windows::Context window)
    {
        value = facade::new{Model}(window, &f.models, {1})!!;
        check(@fault_is(f.app.flush(), gpui::BORROW_CONFLICT) && @fault_is(f.app.discard_created(), gpui::BORROW_CONFLICT),
            "Active retained window scope blocks creation delivery/discard");
    }!!;
    render_reference = value; check(f.b.render()!!, "Later B render publishes current-window reference");
    expected_creation = f.a; expected_current = f.b;
    first_subscription = created::observe_new{Model}(&f.app, &window_seen)!!;
    check(f.app.flush()!! == 1 && calls == 1, "Window creation callback runs after explicit flush");
    bool found = facade::@with_window{Model}(&f.app, value.id(&f.app)!!; windows::Context window)
    { check(window.handle.id.equals(f.b.id), "Creation delivery never overwrites later committed current B"); }!!;
    check(found && @fault_is(saved_event.window(), gpui::STALE_CONTEXT) &&
        @fault_is(saved_window.app(), windows::STALE_WINDOW_SCOPE), "Callback views expire and current association stays B");
    first_subscription.cancel()!!; value.release()!!; render_reference = {};
    // Close/reuse A before delivery. No creation route may redirect to its slot.
    f.a.@update(&f.app; windows::Context window) { value = facade::new{Model}(window, &f.models, {2})!!; }!!;
    f.a.remove()!!;
    ui::views::AnyView prepared = ui::view::erase_clone{Root}(&f.erased, f.va)!!;
    f.a = f.windows.create(&prepared)!!; expected_creation = {};
    first_subscription = created::observe_new{Model}(&f.app, &window_seen)!!;
    check(f.app.flush()!! == 1, "Closed creation slot yields no-window despite slot reuse");
    first_subscription.cancel()!!; value.release()!!;
    f.a.@update(&f.app; windows::Context window) { value = facade::new{Model}(window, &f.models, {3})!!; }!!;
    f.windows.remove_all()!!; f.windows.close()!!; mem::free(f.windows); f.windows = null; f.a = {}; f.b = {};
    first_subscription = created::observe_new{Model}(&f.app, &window_seen)!!;
    check(f.app.flush()!! == 1, "Freed registry is never dereferenced by pending creation route");
    first_subscription.cancel()!!; value.release()!!; f.close(); mem::free(f);
    // First listener removes creation A; next listener and next packet see none.
    reset(); f = mem::new(WindowFixture); f.init(); Entity second_value;
    f.a.@update(&f.app; windows::Context window)
    {
        value = facade::new{Model}(window, &f.models, {1})!!;
        second_value = facade::new{Model}(window, &f.models, {2})!!;
    }!!;
    mode = 4; first_subscription = created::observe_new{Model}(&f.app, &primary)!!;
    second_subscription = created::observe_new{Model}(&f.app, &second)!!;
    check(f.app.flush()!! == 4 && log_count == 8 && log[1] == 1 && log[3] == 0 && log[5] == 0 && log[7] == 0,
        "Removal clears both in-flight and pending packet routes between observers");
    first_subscription.cancel()!!; second_subscription.cancel()!!;
    value.release()!!; second_value.release()!!; f.close(); mem::free(f);
    reset(); f = mem::new(WindowFixture); f.init(); expected_creation = f.a;
    gpui::Subscription root_observer = created::observe_new{Root}(&f.app, &root_seen)!!;
    windows::VisualOrigin origin = windows::visual_origin(&f.app, f.a)!!;
    Root source = {40};
    entity::Entity{Root} made = visual::@new_window_entity{Root}(origin, &f.roots, &source; entity::Construction{Root} model, windows::Context window)
    { (void)model; (void)window; }!!;
    source.number = 41;
    entity::Entity{Root} replacement = visual::@replace_root_view{Root}(origin, &f.roots, &source, &render_root; entity::Construction{Root} model, windows::Context window)
    { (void)model; (void)window; }!!;
    check(queued(&f.app) == 2 && !calls && f.app.flush()!! == 2 && calls == 2,
        "Both visual new and installed builder replacement publish strong Created effects");
    root_observer.cancel()!!; made.release()!!; replacement.release()!!; f.close(); mem::free(f);
}
fn void run()
{
    storage_boundary_and_lifetime(); listener_order_and_next_wave(); owned_and_discard(); nested_order();
    admission_and_rollback(); queue_and_effect_pressure(); observer_guards(); window_routes();
    io::printn("Creation observer checks passed: high-level strong queue, raw storage boundary, per-packet listeners, staged ownership, explicit drain and safe creation-window routes");
}
