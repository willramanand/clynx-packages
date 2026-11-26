module deferred_checks;
import gpui @public, gpui::entity, gpui::deferred, gpui::deferred_app, gpui::deferred_values;
import gpui::globals, gpui::global_observation, gpui::observation, ownership, std::io, libc;
struct State { uint count, last; }
struct Payload { uint value; bool again, fail, cancel; }
struct Other { uint value; }
alias States = entity::Store{State};
alias Item = entity::Entity{State};
alias Context = entity::Context{State};
alias View = deferred_values::View{Payload};
uint[256] log;
uint log_count;
View escaped;
excuse { EXPECTED_EXIT, INVALID_RESOURCE }
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("DEFERRED CHECK FAILED: %s", message); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch err = #expression) return err == expected;
    return false;
}
fn void? app_callback(View capture, gpui::App* app)
{
    Payload value = capture.read()!; escaped = capture;
    check(capture.token.status()!.phase == gpui::DeferredPhase.RUNNING, "Callback status is running during payload scope");
    deferred_values::View{Other} wrong = {capture.token};
    check(@fault_is(wrong.read(), gpui::STALE_DEFERRED), "Wrong payload type rejects before erased access");
    check(@fault_is(app.flush(), gpui::REENTRANT_FLUSH) && @fault_is(app.discard_deferred(), gpui::REENTRANT_FLUSH), "Deferred callback cannot recursively flush/discard");
    log[log_count++] = value.value;
    if (value.again) (void)deferred_app::schedule{Payload}(app, {.value = 99}, &app_callback)!;
    if (value.cancel) { gpui::Deferred self = capture.token; self.cancel()!; check(capture.read()!.value == value.value, "Running self cancellation preserves payload until return"); }
    if (value.fail) return EXPECTED_EXIT~;
}
fn void? target_callback(View capture, Context context)
{
    Payload value = capture.read()!; escaped = capture;
    State state = context.read()!; state.count++; state.last = value.value; context.set(state)!;
    if (value.fail) return EXPECTED_EXIT~;
}
fn void basic()
{
    gpui::App app; app.init()!!; States states; states.init(&app)!!; Item target = states.new({})!!;
    Payload value = {.value = 7}; gpui::Deferred task;
    target.@update(&app; Context context)
    {
        task = deferred::schedule{State, Payload}(&app, target, value, &target_callback)!!;
        check(@fault_is(app.flush(), gpui::BORROW_CONFLICT), "Deferred task waits until entity access ends");
    }!!;
    value.value = 999;
    View pending = {task};
    check(task.status()!!.phase == gpui::DeferredPhase.PENDING && @fault_is(pending.read(), gpui::STALE_DEFERRED), "Pending task owns copied capture without exposing it early");
    uint thread = app.thread; app.thread++;
    check(@fault_is(task.status(), gpui::WRONG_THREAD), "Task token uses ordinary runtime thread checks"); app.thread = thread;
    check(app.flush()!! == 1 && target.read(&app)!!.last == 7 && task.status()!!.phase == gpui::DeferredPhase.COMPLETE,
        "Weak target task updates checked state with original copied capture");
    check(@fault_is(escaped.read(), gpui::STALE_DEFERRED) && !app.active_scopes && !app.flushing, "Deferred view expires and target/flush guards clean up");
    gpui::Deferred old = task;
    task = deferred_app::schedule{Payload}(&app, {.value = 8}, &app_callback)!!;
    check(@fault_is(old.status(), gpui::STALE_DEFERRED), "Reused registration rejects stale status authority");
    old.cancel()!!;
    check(!old.app && task.status()!!.phase == gpui::DeferredPhase.PENDING, "Stale scoped cancellation clears only its own handle and preserves replacement");
    gpui::Deferred detached = task; task.detach()!!; log_count = 0;
    check(!task.app && app.flush()!! == 1 && log[0] == 8 && detached.status()!!.phase == gpui::DeferredPhase.COMPLETE, "Detach clears handle without cancelling queued work");
    gpui::Deferred first = deferred_app::schedule{Payload}(&app, {.value = 1, .again = true, .fail = true}, &app_callback)!!;
    gpui::Deferred second = deferred_app::schedule{Payload}(&app, {.value = 2}, &app_callback)!!; log_count = 0;
    check(@fault_is(app.flush(), EXPECTED_EXIT) && log_count == 2 && log[0] == 1 && log[1] == 2 &&
        first.status()!!.phase == gpui::DeferredPhase.FAILED && first.status()!!.error == EXPECTED_EXIT && second.status()!!.phase == gpui::DeferredPhase.COMPLETE,
        "Callback fault preserves terminal status and permits remaining FIFO batch");
    check(app.pending_deferred_count == 1 && app.flush()!! == 1 && log[2] == 99, "Callback-generated deferred work waits next flush even after fault");
    gpui::Deferred self = deferred_app::schedule{Payload}(&app, {.value = 3, .cancel = true}, &app_callback)!!;
    check(app.flush()!! == 1 && self.status()!!.phase == gpui::DeferredPhase.CANCELLED, "Running self cancellation is cooperative and terminal after return");
    target.release()!!; states.close()!!; app.close()!!;
    check(@fault_is(self.status(), gpui::APP_CLOSED), "Closed app rejects task tokens");
}
struct Resource { uint id; bool owned; }
alias ResourceView = deferred_values::View{Resource};
uint strong, drops;
gpui::App* cleanup_app;
ResourceView resource_view;
fn Resource make(uint id) { strong++; return {id, true}; }
fn void Resource.dispose(&self)
{
    if (!self.owned) return;
    check(strong > 0, "Capture resource disposes once per explicit owner"); strong--; drops++; self.owned = false;
    if (cleanup_app)
    {
        check(@fault_is(cleanup_app.close(), gpui::GLOBAL_BUSY), "Capture cleanup rejects recursive close");
        check(@fault_is(resource_view.clone_owned(), gpui::STALE_DEFERRED), "Captured view expires before payload disposal");
        check(@fault_is(deferred_app::schedule{Payload}(cleanup_app, {.value = 77}, &app_callback), gpui::GLOBAL_BUSY), "Cleanup cannot enqueue new app work");
    }
}
fn Resource? Resource.clone(&self) { if (!self.owned) return INVALID_RESOURCE~; return make(self.id); }
fn void? resource_callback(ResourceView capture, gpui::App* app)
{
    resource_view = capture;
    Resource* installed = gpui::deferred_payload(capture.token, Resource)!!;
    check(@fault_is(deferred_app::adopt{Resource}(app, installed, &resource_callback), gpui::INVALID_ENTITY_STATE) && installed.owned,
        "Running capture cannot be alias-adopted into a second task");
    Resource copy = capture.clone_owned()!;
    gpui::App* previous = cleanup_app; cleanup_app = null; copy.dispose(); cleanup_app = previous;
}
fn void? failed_future(entity::Reservation{State}* reservation, State* candidate, Item* future, gpui::Deferred* task, Resource* payload)
{
    (void)reservation.@construct(candidate; entity::Construction{State} construction)
    {
        *future = construction.entity()!;
        *task = deferred::adopt{State, Resource}(construction.app()!, *future, payload, &target_resource)!;
        return EXPECTED_EXIT~;
    }!;
}
fn void cancelled_future()
{
    strong = drops = 0;
    gpui::App app; app.init()!!; States states; states.init(&app)!!;
    entity::Reservation{State} reservation = states.reserve()!!; State candidate; Item future; gpui::Deferred task;
    Resource payload = make(6);
    check(@fault_is(failed_future(&reservation, &candidate, &future, &task, &payload), EXPECTED_EXIT) && !payload.owned,
        "Builder can schedule owned deferred work using future identity");
    reservation.cancel()!!;
    check(!app.flush()!! && task.status()!!.phase == gpui::DeferredPhase.CANCELLED && !strong && drops == 1,
        "Cancelled future target skips callback and records cancellation while disposing capture");
    future.release()!!; states.close()!!; app.close()!!;
}
fn void? target_resource(ResourceView capture, Context context) { (void)capture; context.set({1, 1})!; }
fn void resources()
{
    strong = drops = 0;
    gpui::App app; app.init()!!; States states; states.init(&app)!!; Item target = states.new({})!!;
    Resource source = make(1);
    gpui::Deferred task = deferred_app::adopt{Resource}(&app, &source, &resource_callback)!!;
    check(!source.owned && strong == 1 && !drops, "Adoption clears capture source without implicit retain");
    cleanup_app = &app;
    check(app.flush()!! == 1 && !strong && drops == 2, "Explicit clone and original capture each dispose once"); cleanup_app = null;
    source = make(2); task = deferred_app::adopt{Resource}(&app, &source, &resource_callback)!!;
    resource_view = {task}; gpui::Deferred copied = task; cleanup_app = &app; task.cancel()!!; cleanup_app = null;
    check(!task.app && !strong && copied.status()!!.phase == gpui::DeferredPhase.CANCELLED && !app.flush()!!, "Pending cancellation disposes resource and skips callback");
    source = make(3); task = deferred::adopt{State, Resource}(&app, target, &source, &target_resource)!!;
    target.release()!!;
    check(!strong && task.status()!!.phase == gpui::DeferredPhase.CANCELLED, "Weak target retirement cancels and disposes captured ownership");
    Item replacement = states.new({})!!;
    check(!app.flush()!! && !replacement.read(&app)!!.count, "Reused target slot cannot receive cancelled deferred work");
    replacement.release()!!; states.close()!!;
    source = make(4); task = deferred_app::adopt{Resource}(&app, &source, &resource_callback)!!;
    resource_view = {task}; cleanup_app = &app; app.close()!!; cleanup_app = null;
    check(!strong && drops == 5, "App close cancels and disposes pending capture exactly once");
}
fn void? entity_changed(entity::WeakEntity{State} source, Context context) { (void)source; (void)context; log[log_count++] = 100; }
fn void? global_changed(Context context) { (void)context; log[log_count++] = 200; }
fn void order_and_discard()
{
    gpui::App app; app.init()!!; States states; states.init(&app)!!; Item source = states.new({})!!; Item target = states.new({})!!;
    gpui::Subscription entity_sub = observation::observe{State, State}(&app, source, target, &entity_changed)!!;
    gpui::Subscription global_sub = global_observation::observe{Other, State}(&app, target, &global_changed)!!;
    globals::set{Other}(&app, {1})!!;
    (void)deferred_app::schedule{Payload}(&app, {.value = 1}, &app_callback)!!;
    source.@update(&app; Context context) { context.notify()!!; }!!;
    (void)deferred_app::schedule{Payload}(&app, {.value = 2}, &app_callback)!!; log_count = 0;
    check(app.flush()!! == 4 && log_count == 4 && log[0] == 200 && log[1] == 1 && log[2] == 100 && log[3] == 2,
        "Deferred callbacks retain mixed global/entity FIFO effect order");
    globals::set{Other}(&app, {2})!!; gpui::Deferred discarded = deferred_app::schedule{Payload}(&app, {.value = 3}, &app_callback)!!;
    source.@update(&app; Context context) { context.notify()!!; }!!;
    app.discard_deferred()!!; log_count = 0;
    check(discarded.status()!!.phase == gpui::DeferredPhase.CANCELLED && app.flush()!! == 2 && log[0] == 200 && log[1] == 100,
        "Explicit discard cancels deferred work and preserves other effect order");
    entity_sub.cancel()!!; global_sub.cancel()!!; source.release()!!; target.release()!!; states.close()!!; app.close()!!;
}
struct EntityCapture { Item owner; }
fn void EntityCapture.dispose(&self) { if (self.owner.store) self.owner.release()!!; }
fn void? unused_owner(deferred_values::View{EntityCapture} capture, gpui::App* app) { (void)capture; (void)app; }
fn void limits()
{
    gpui::App app; app.init()!!;
    for (uint i = 0; i < gpui::LIMIT; i++) (void)deferred_app::schedule{Payload}(&app, {.value = i}, &app_callback)!!;
    Resource source = make(5);
    check(@fault_is(deferred_app::adopt{Resource}(&app, &source, &resource_callback), gpui::CAPACITY) && source.owned && strong == 1,
        "Full deferred registry preserves unadmitted source ownership");
    app.discard_deferred()!!;
    foreach (&slot : app.deferred) slot.generation = ulong::max;
    check(@fault_is(deferred_app::adopt{Resource}(&app, &source, &resource_callback), gpui::GENERATION_EXHAUSTED) && source.owned,
        "Exhausted registration generations preserve captured source");
    source.dispose(); app.close()!!;
    gpui::App dependent; dependent.init()!!; States states; states.init(&dependent)!!;
    EntityCapture capture = {states.new({})!!}; entity::WeakEntity{State} weak = capture.owner.downgrade()!!;
    (void)deferred_app::adopt{EntityCapture}(&dependent, &capture, &unused_owner)!!;
    check(!capture.owner.store && @fault_is(states.close(), ownership::OWNERS_REMAIN) && @fault_is(dependent.close(), ownership::OWNERS_REMAIN),
        "Explicit captured entity ownership preserves store/app lifetime preconditions");
    dependent.discard_deferred()!!;
    check(@fault_is(weak.upgrade(), ownership::STALE_HANDLE), "Explicit discard releases captured app-dependent resource");
    states.close()!!; dependent.close()!!;
}
fn void run()
{
    basic(); resources(); order_and_discard(); cancelled_future(); limits();
    io::printn("Deferred checks passed: copied/owned captures, weak targets, FIFO effects, checked views/status, explicit cancellation/detach, callback fault cleanup, discard/shutdown and capacity/generation rollback");
}
