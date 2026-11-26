module global_checks;
import ownership, gpui, gpui::globals, gpui::global_observation, gpui::entity, std::io, libc;
struct Settings { uint number; }
struct Other { uint number; }
struct Tracker { uint count, last; bool again, fail, cancel; }
alias SettingsContext = globals::Context{Settings};
alias OtherContext = globals::Context{Other};
alias Trackers = entity::Store{Tracker};
alias Target = entity::Entity{Tracker};
alias TargetContext = entity::Context{Tracker};
excuse { EXPECTED_EXIT, CLONE_FAILED }
gpui::Subscription subscription;
gpui::Subscription replaced_subscription;
Target replacement_target;
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("GLOBAL CHECK FAILED: %s", message); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch err = #expression) return err == expected;
    return false;
}
fn void? write_then_fail(gpui::App* app)
{
    globals::@update{Settings}(app; SettingsContext context)
    {
        context.set({99})!; return EXPECTED_EXIT~;
    }!;
}
fn void values()
{
    gpui::App app; app.init()!!;
    check(!globals::has{Settings}(&app)!! && @fault_is(globals::get{Settings}(&app), gpui::MISSING_GLOBAL), "Missing typed global is explicit");
    Settings out = {4242};
    check(!globals::try_get{Settings}(&app, &out)!! && out.number == 4242, "Missing optional global preserves caller output");
    check(globals::ensure{Settings}(&app, {7})!! && !globals::ensure{Settings}(&app, {8})!! && globals::get{Settings}(&app)!!.number == 7,
        "Ensure installs once per app/type without overwriting existing value");
    globals::set{Other}(&app, {11})!!;
    gpui::App second; second.init()!!; globals::set{Settings}(&second, {20})!!;
    check(globals::get{Settings}(&second)!!.number == 20 && globals::get{Settings}(&app)!!.number == 7, "Same global type is isolated by app");
    SettingsContext saved;
    globals::@read{Settings}(&app; SettingsContext context)
    {
        saved = context;
        check(context.read()!!.number == 7 && context.revision()!! == 1, "Checked value scope reads copied state/revision");
        check(@fault_is(context.set({8}), gpui::READ_ONLY), "Read scope rejects mutation");
        check(@fault_is(globals::set{Settings}(&app, {9}), gpui::BORROW_CONFLICT), "External replacement cannot destroy borrowed payload");
        check(@fault_is(globals::take{Settings}(&app), gpui::BORROW_CONFLICT), "Transfer cannot remove borrowed payload");
        OtherContext wrong = {context.token};
        check(@fault_is(wrong.read(), gpui::STALE_GLOBAL), "Wrong typed scope rejects before erased-payload cast");
        globals::@read{Settings}(&app; SettingsContext nested) { check(nested.read()!!.number == 7, "Concurrent readers allowed"); }!!;
        check(@fault_is(app.flush(), gpui::BORROW_CONFLICT), "Flush does not deliver observers inside a global borrow");
        check(@fault_is(app.close(), ownership::OWNERS_REMAIN), "App cannot close while scope is live");
    }!!;
    check(@fault_is(saved.read(), gpui::STALE_GLOBAL), "Copied context retires on ordinary scope exit");
    globals::@update{Settings}(&app; SettingsContext context)
    {
        check(@fault_is(globals::get{Settings}(&app), gpui::BORROW_CONFLICT), "Writer excludes independent readers");
        context.set({8})!!; context.set({9})!!;
    }!!;
    check(globals::get{Settings}(&app)!!.number == 9 && globals::get{Other}(&app)!!.number == 11, "Updates preserve type separation");
    check(@fault_is(write_then_fail(&app), EXPECTED_EXIT) && !app.active_scopes && globals::get{Settings}(&app)!!.number == 99,
        "Fault exit retires scope while preserving already committed write");
    check(globals::remove{Settings}(&app)!!.number == 99 && !globals::has{Settings}(&app)!!, "Value removal transfers copied value and retires entry");
    globals::set{Settings}(&app, {5})!!;
    check(@fault_is(saved.read(), gpui::STALE_GLOBAL), "Reinstallation cannot revive old context token");
    uint thread = app.thread; app.thread++;
    check(@fault_is(globals::get{Settings}(&app), gpui::WRONG_THREAD), "Thread check remains an ordinary runtime branch");
    app.thread = thread;
    app.clear_globals()!!; check(!globals::has{Other}(&app)!!, "Explicit clear removes all types");
    app.close()!!; second.close()!!;
    check(@fault_is(globals::get{Settings}(&app), gpui::APP_CLOSED), "Closed app rejects global access");
}
fn void? observed(TargetContext context)
{
    gpui::App* app = context.app()!;
    check(@fault_is(app.flush(), gpui::REENTRANT_FLUSH), "Global callback cannot recursively flush");
    Tracker state = context.read()!; Settings value;
    bool present = globals::try_get{Settings}(app, &value)!;
    state.count++; state.last = present ? value.number : 0;
    bool again = state.again; bool fail = state.fail; bool cancel = state.cancel;
    state.again = state.fail = state.cancel = false; context.set(state)!;
    if (again) globals::set{Settings}(app, {value.number + 1})!;
    if (cancel) subscription.cancel()!;
    if (fail) return EXPECTED_EXIT~;
}
fn void observations()
{
    gpui::App app; app.init()!!; Trackers trackers; trackers.init(&app)!!;
    Target target = trackers.new({})!!;
    subscription = global_observation::observe{Settings, Tracker}(&app, target, &observed)!!;
    globals::set{Settings}(&app, {1})!!; globals::set{Settings}(&app, {2})!!; globals::set{Settings}(&app, {3})!!;
    check(target.read(&app)!!.count == 0, "Global notifications are deferred");
    check(app.flush()!! == 1 && target.read(&app)!!.count == 1 && target.read(&app)!!.last == 3, "Changes coalesce by type and observer reads latest value");
    target.@update(&app; TargetContext context) { Tracker value = context.read()!!; value.again = true; context.set(value)!!; }!!;
    globals::set{Settings}(&app, {4})!!;
    check(app.flush()!! == 1 && target.read(&app)!!.last == 4 && globals::get{Settings}(&app)!!.number == 5,
        "Callback may commit another global value without recursive delivery");
    check(app.flush()!! == 1 && target.read(&app)!!.last == 5, "Callback-generated notification waits next flush");
    (void)globals::remove{Settings}(&app)!!;
    check(app.flush()!! == 1 && !target.read(&app)!!.last, "Removal observer sees absent value explicitly");
    target.@update(&app; TargetContext context) { Tracker value = context.read()!!; value.fail = true; context.set(value)!!; }!!;
    globals::set{Settings}(&app, {6})!!;
    check(@fault_is(app.flush(), EXPECTED_EXIT) && !app.active_scopes && !app.flushing, "Callback fault releases checked scope and flush guard");
    target.@update(&app; TargetContext context) { Tracker value = context.read()!!; value.cancel = true; context.set(value)!!; }!!;
    globals::set{Settings}(&app, {7})!!; check(app.flush()!! == 1, "Global observer can cancel itself safely while running");
    globals::set{Settings}(&app, {8})!!; check(!app.flush()!!, "Cancelled observer receives no later delivery");
    subscription = global_observation::observe{Settings, Tracker}(&app, target, &observed)!!;
    globals::set{Settings}(&app, {9})!!; target.release()!!;
    Target replacement = trackers.new({})!!;
    check(!app.flush()!! && !replacement.read(&app)!!.count, "Weak target disposal and object reuse cannot redirect callback");
    subscription.cancel()!!; replacement.release()!!; trackers.close()!!; app.close()!!;
}
fn void? replace_observer(TargetContext context)
{
    Tracker state = context.read()!; bool replace = state.again;
    state.count++; state.again = false; context.set(state)!;
    if (replace)
    {
        replaced_subscription.cancel()!;
        replaced_subscription = global_observation::observe{Settings, Tracker}(context.app()!, replacement_target, &observed)!;
    }
}
fn void observer_snapshot()
{
    gpui::App app; app.init()!!; Trackers trackers; trackers.init(&app)!!;
    Target driver = trackers.new({.again = true})!!;
    Target recipient = trackers.new({})!!; replacement_target = recipient;
    subscription = global_observation::observe{Settings, Tracker}(&app, driver, &replace_observer)!!;
    replaced_subscription = global_observation::observe{Settings, Tracker}(&app, recipient, &observed)!!;
    globals::set{Settings}(&app, {1})!!;
    check(app.flush()!! == 1 && !recipient.read(&app)!!.count,
        "Observer slot replacement during delivery cannot join the snapshotted batch");
    globals::set{Settings}(&app, {2})!!;
    check(app.flush()!! == 2 && driver.read(&app)!!.count == 2 && recipient.read(&app)!!.last == 2,
        "New observer generation receives the next global change");
    subscription.cancel()!!; replaced_subscription.cancel()!!; replacement_target = {};
    driver.release()!!; recipient.release()!!; trackers.close()!!; app.close()!!;
}
uint[8] strong;
uint[32] drops;
uint drop_count;
gpui::App* cleanup_app;
bool require_guard;
struct Service { uint id; bool owned; }
struct Later { Service service; }
struct EntityService { Target target; }
fn void EntityService.dispose(&self) { self.target.release()!!; }
fn Service make(uint id) { strong[id]++; return {id, true}; }
fn void Service.dispose(&self)
{
    if (!self.owned) return;
    check(strong[self.id] > 0, "Service disposed once per owned lease"); strong[self.id]--;
    drops[drop_count++] = self.id; self.owned = false;
    if (cleanup_app)
    {
        check(globals::get{Settings}(cleanup_app)!!.number == 42, "Cleanup can read surviving dependency");
        if (require_guard) check(@fault_is(globals::set{Settings}(cleanup_app, {0}), gpui::GLOBAL_BUSY) &&
            @fault_is(cleanup_app.flush(), gpui::GLOBAL_BUSY) && @fault_is(cleanup_app.close(), gpui::GLOBAL_BUSY),
            "Cleanup cannot mutate registry, flush or recursively close app");
    }
}
fn Service? Service.clone(&self)
{
    if (!self.owned) return CLONE_FAILED~;
    return make(self.id);
}
fn void Later.dispose(&self) { self.service.dispose(); }
fn void services()
{
    strong = {}; drops = {}; drop_count = 0;
    gpui::App app; app.init()!!; globals::set{Settings}(&app, {42})!!; cleanup_app = &app;
    Service source = make(1); globals::adopt{Service}(&app, &source)!!;
    check(!source.owned && strong[1] == 1, "Service adopt clears source without implicit retain");
    Service independent;
    globals::@read{Service}(&app; globals::Context{Service} context)
    {
        independent = context.clone_owned()!!;
        Service blocked = make(2);
        check(@fault_is(globals::adopt{Service}(&app, &blocked), gpui::BORROW_CONFLICT) && blocked.owned && strong[1] == 2,
            "Failed service replacement preserves source and borrowed old service");
        blocked.dispose();
    }!!;
    independent.dispose();
    Service replacement = make(2); require_guard = true; globals::adopt{Service}(&app, &replacement)!!; require_guard = false;
    check(!replacement.owned && !strong[1] && strong[2] == 1, "Replacement disposes previous service after ownership admission");
    Service transferred = globals::take{Service}(&app)!!;
    check(transferred.owned && strong[2] == 1 && !globals::has{Service}(&app)!!, "Explicit service take transfers without disposal");
    transferred.dispose();
    source = make(3); globals::adopt{Service}(&app, &source)!!;
    Later later = {make(4)}; globals::adopt{Later}(&app, &later)!!;
    uint before = drop_count; require_guard = true; app.clear_globals()!!; require_guard = false;
    check(drops[before] == 4 && drops[before + 1] == 3 && !strong[3] && !strong[4], "Clear disposes latest service first while earlier dependency remains");
    globals::set{Settings}(&app, {42})!!; source = make(5); globals::adopt{Service}(&app, &source)!!;
    before = drop_count; require_guard = true; app.close()!!; require_guard = false; cleanup_app = null;
    check(drop_count == before + 1 && drops[before] == 5 && !strong[5], "App close disposes owned global service exactly once");
}
fn void run()
{
    values(); observations(); observer_snapshot(); services(); dependent_service(); limits(); queue_preflight();
    io::printn("App global checks passed: app/type isolation, checked read/update scopes, deferred weak observers, explicit service adopt/clone/take, borrow rollback and reverse teardown");
}
fn void dependent_service()
{
    gpui::App app; app.init()!!; Trackers trackers; trackers.init(&app)!!;
    EntityService service = {trackers.new({})!!};
    entity::WeakEntity{Tracker} weak = service.target.downgrade()!!;
    globals::adopt{EntityService}(&app, &service)!!;
    check(!service.target.pin.lease && @fault_is(app.close(), ownership::OWNERS_REMAIN) && globals::has{EntityService}(&app)!!,
        "App close preserves a global service when external store/entity lifetimes remain");
    app.clear_globals()!!;
    check(@fault_is(weak.upgrade(), ownership::STALE_HANDLE), "Explicit service teardown releases its owned entity");
    trackers.close()!!; app.close()!!;
}
fn void queue_preflight()
{
    gpui::App app; app.init()!!; Trackers trackers; trackers.init(&app)!!;
    Target target = trackers.new({})!!; target.@update(&app; TargetContext context) { context.notify()!!; }!!;
    globals::set{Settings}(&app, {1})!!;
    uint pending = app.pending_count; app.pending_globals_count = gpui::LIMIT + 1;
    check(@fault_is(app.flush(), gpui::CAPACITY) && app.pending_count == pending && !app.flushing,
        "Malformed global queue bound rejects before consuming an entity notification batch");
    app.pending_globals_count = 1; app.pending_count = gpui::LIMIT + 1;
    check(@fault_is(app.flush(), gpui::CAPACITY) && app.pending_globals_count == 1 && !app.flushing,
        "Malformed entity queue bound preserves the pending global batch");
    app.pending_count = pending; (void)app.flush()!!;
    target.release()!!; trackers.close()!!; app.close()!!;
}
fn void nested_read(gpui::App* app, uint depth)
{
    globals::@read{Settings}(app; SettingsContext context)
    {
        if (depth == gpui::LIMIT)
        {
            check(@fault_is(globals::get{Settings}(app), gpui::CAPACITY) && context.read()!!.number == 10,
                "Full scope capacity rejects another reader without corrupting live borrow");
        }
        else { nested_read(app, depth + 1); }
    }!!;
}
fn void limits()
{
    gpui::App app; app.init()!!;
    $for var $size = 1; $size <= gpui::LIMIT; $size++:
        globals::set{char[$size]}(&app, {})!!;
    $endfor
    check(@fault_is(globals::set{Settings}(&app, {1}), gpui::CAPACITY), "Full typed global table reports capacity");
    Service source = make(6);
    check(@fault_is(globals::adopt{Service}(&app, &source), gpui::CAPACITY) && source.owned && strong[6] == 1,
        "Full table cannot clear or dispose unadmitted service source");
    app.clear_globals(false)!!;
    check(@fault_is(globals::adopt{Service}(&app, &source), gpui::CAPACITY) && source.owned && !globals::has{Service}(&app)!!,
        "Full notification queue independently preserves ownership and absent global");
    (void)app.flush()!!;
    globals::adopt{Service}(&app, &source)!!; (void)globals::erase{Service}(&app)!!;
    check(!strong[6], "Service admission succeeds after notification capacity is released");
    globals::set{Settings}(&app, {10})!!; nested_read(&app, 1);
    check(!app.active_scopes, "Maximum nested reads unwind all scope tokens");
    (void)app.flush()!!;
    foreach (&slot : app.globals) { if (slot.payload && slot.value_type == Settings) slot.revision = ulong::max; }
    globals::@update{Settings}(&app; SettingsContext context)
    {
        check(@fault_is(context.set({11}), gpui::GENERATION_EXHAUSTED) && context.read()!!.number == 10 && !app.pending_globals_count,
            "Revision exhaustion rejects before value and notification publication");
    }!!;
    check(@fault_is(globals::set{Settings}(&app, {12}), gpui::GENERATION_EXHAUSTED) && globals::get{Settings}(&app)!!.number == 10,
        "Replacement also preserves revision-exhausted value");
    (void)globals::erase{Settings}(&app)!!;
    app.global_order = ulong::max; source = make(6);
    check(@fault_is(globals::adopt{Service}(&app, &source), gpui::GENERATION_EXHAUSTED) && source.owned,
        "Publication-order exhaustion cannot consume owned service");
    source.dispose(); app.close()!!;
}
