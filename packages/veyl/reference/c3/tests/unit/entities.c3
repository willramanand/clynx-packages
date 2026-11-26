module entity_checks;
import gpui, gpui::entity, gpui::observation, ownership, std::io, libc;

struct Value { int number; }
struct Tracker { uint deliveries; int last; bool again, cancel_self, fail, register_late; }
alias Values = entity::Store{Value};
alias Item = entity::Entity{Value};
alias Read = entity::Context{Value};
alias Trackers = entity::Store{Tracker};
alias Target = entity::Entity{Tracker};
alias Write = entity::Context{Tracker};
alias WeakValue = entity::WeakEntity{Value};
gpui::Subscription self_subscription, added_subscription;
entity::WeakEntity{Tracker} late_target;
excuse { EXPECTED_EXIT }

fn void check(bool condition, String message)
{
    if (!condition) { io::eprintfn("ENTITY CHECK FAILED: %s", message); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch err = #expression) return err == expected;
    return false;
}

fn void? write_then_fail(Item item, gpui::App* app)
{
    item.@update(app; Read context)
    {
        context.set({9})!;
        return EXPECTED_EXIT~;
    }!;
}

fn void? enter_update(Item item, gpui::App* app)
{
    item.@update(app; Read context) { (void)context.read()!; }!;
}

fn void? basic_callback(WeakValue subject, Write context)
{
    Value value = subject.read(context.app()!)!;
    Tracker tracker = context.read()!;
    tracker.deliveries++;
    tracker.last = value.number;
    context.set(tracker)!;
}

fn void? callback(WeakValue subject, Write context)
{
    gpui::App* app = context.app()!;
    check(@fault_is(app.flush(), gpui::REENTRANT_FLUSH), "Recursive flush must fault");
    Tracker flags = context.read()!;
    basic_callback(subject, context)!;
    Tracker tracker = context.read()!;
    tracker.again = tracker.cancel_self = tracker.fail = tracker.register_late = false;
    context.set(tracker)!;
    if (flags.cancel_self) self_subscription.cancel()!;
    if (flags.register_late)
    {
        Item source = subject.upgrade()!;
        defer source.release()!!;
        Target target = late_target.upgrade()!;
        defer target.release()!!;
        added_subscription = observation::observe{Value, Tracker}(app, source, target, &basic_callback)!;
    }
    if (flags.again)
    {
        Item source = subject.upgrade()!;
        defer source.release()!!;
        source.@update(app; Read update) { update.set({10})!; }!;
    }
    if (flags.fail) return EXPECTED_EXIT~;
}

fn void scopes()
{
    gpui::App app;
    app.init()!!;
    Values store;
    store.init(&app)!!;
    Item item = store.new({1})!!;
    Item copied = item;
    Item independent = item.clone()!!;
    WeakValue weak = item.downgrade()!!;
    Read escaped;
    item.@read(&app; Read context)
    {
        escaped = context;
        check(item.read(&app)!!.number == 1, "Shared reads must nest");
        check(@fault_is(context.set({2}), gpui::READ_ONLY), "Read scope cannot set");
        check(@fault_is(enter_update(item, &app), gpui::BORROW_CONFLICT), "Writer cannot enter a read scope");
        check(@fault_is(app.flush(), gpui::BORROW_CONFLICT), "Flush cannot enter a scope");
    }!!;
    check(@fault_is(escaped.read(), gpui::STALE_CONTEXT), "Escaped context must expire");
    item.@update(&app; Read context)
    {
        check(@fault_is(escaped.read(), gpui::STALE_CONTEXT), "Scope reuse cannot revive a copy");
        check(@fault_is(item.read(&app), gpui::BORROW_CONFLICT), "Writer excludes reads");
        check(@fault_is(enter_update(item, &app), gpui::BORROW_CONFLICT), "Writer excludes writers");
        context.set({3})!!;
        check(context.revision()!! == 1, "Committed writes increment revision");
    }!!;
    check(@fault_is(write_then_fail(item, &app), EXPECTED_EXIT), "Fault must propagate");
    check(item.read(&app)!!.number == 9 && app.active_scopes == 0, "Fault exit keeps committed state and releases borrow");
    check(app.pending_count == 1, "Multiple writes coalesce");
    (void)app.flush()!!;
    gpui::App other;
    other.init()!!;
    check(@fault_is(item.read(&other), gpui::WRONG_APP), "Foreign app cannot access entity");
    other.close()!!;
    gpui::App* copied_app = mem::new(gpui::App);
    *copied_app = app;
    check(@fault_is(copied_app.invalidate(), gpui::APP_MOVED), "Copied app must reject use");
    mem::free(copied_app);
    Values* copied_store = mem::new(Values);
    *copied_store = store;
    check(@fault_is(copied_store.close(), gpui::STORE_MOVED), "Copied store must reject use");
    mem::free(copied_store);
    uint thread = app.thread;
    app.thread = thread + 1;
    check(@fault_is(item.read(&app), gpui::WRONG_THREAD), "Wrong-thread identity must fault before access");
    app.thread = thread;
    check(@fault_is(store.close(), ownership::OWNERS_REMAIN), "Store cannot close while owned");
    item.release()!!;
    check(@fault_is(copied.read(&app), ownership::STALE_HANDLE), "Entity assignment aliases its lease");
    check(independent.read(&app)!!.number == 9, "Explicit clone retains independently");
    independent.@update(&app; Read context)
    {
        independent.release()!!;
        check(context.read()!!.number == 9, "Scope pins its entity after external release");
        Item from_context = context.entity()!!;
        from_context.release()!!;
    }!!;
    check(@fault_is(weak.upgrade(), ownership::STALE_HANDLE), "Scope's final release expires weak entity");
    Item reused = store.new({4})!!;
    check(@fault_is(weak.upgrade(), ownership::STALE_HANDLE), "Entity reuse cannot revive weak handle");
    reused.release()!!;
    Item zero;
    check(@fault_is(zero.clone(), gpui::APP_CLOSED), "Zero entity clone must fault");
    check(@fault_is(zero.downgrade(), gpui::APP_CLOSED), "Zero entity downgrade must fault");
    store.close()!!;
    app.close()!!;
}

fn void observations()
{
    gpui::App app;
    app.init()!!;
    Values values;
    values.init(&app)!!;
    Trackers trackers;
    trackers.init(&app)!!;
    Item source = values.new({1})!!;
    Target target = trackers.new({})!!;
    Target late = trackers.new({})!!;
    late_target = late.downgrade()!!;
    self_subscription = observation::observe{Value, Tracker}(&app, source, target, &callback)!!;
    source.@update(&app; Read context) { context.set({2})!!; context.set({3})!!; }!!;
    check(target.read(&app)!!.deliveries == 0, "Notifications are deferred");
    check(app.flush()!! == 1 && target.read(&app)!!.last == 3, "One delivery observes latest coalesced value");
    check(app.flush()!! == 0, "Delivery-generated work waits for another flush");
    target.@update(&app; Write context) { context.set({.again = true, .register_late = true})!!; }!!;
    source.@update(&app; Read context) { context.notify()!!; }!!;
    check(app.flush()!! == 1, "New subscription does not join current batch");
    check(late.read(&app)!!.deliveries == 0 && source.read(&app)!!.number == 10, "Callback may queue next-turn mutation");
    check(app.flush()!! == 2 && late.read(&app)!!.last == 10, "Next flush includes queued notification and late observer");
    (void)app.flush()!!;
    target.@update(&app; Write context) { context.set({.cancel_self = true})!!; }!!;
    source.@update(&app; Read context) { context.notify()!!; }!!;
    gpui::Subscription stale = self_subscription;
    check(app.flush()!! == 2 && !self_subscription.app, "Self cancellation keeps capture alive through return");
    gpui::Subscription replacement = observation::observe{Value, Tracker}(&app, source, target, &callback)!!;
    stale.cancel()!!;
    target.@update(&app; Write context) { context.set({.fail = true})!!; }!!;
    source.@update(&app; Read context) { context.notify()!!; }!!;
    uint before = late.read(&app)!!.deliveries;
    check(@fault_is(app.flush(), EXPECTED_EXIT), "Observer error must propagate after cleanup");
    check(late.read(&app)!!.deliveries == before + 1 && app.active_scopes == 0, "Observer fault allows other deliveries and releases guards");
    replacement.cancel()!!;
    source.@update(&app; Read context) { context.notify()!!; }!!;
    late.release()!!;
    check(app.flush()!! == 0, "Target retirement cancels weak observation");
    added_subscription.cancel()!!;
    late_target = {};
    gpui::Subscription retiring = observation::observe{Value, Tracker}(&app, source, target, &basic_callback)!!;
    source.@update(&app; Read context) { context.notify()!!; }!!;
    source.release()!!;
    check(app.flush()!! == 0, "Subject retirement cancels observation");
    retiring.cancel()!!;
    target.release()!!;
    trackers.close()!!;
    values.close()!!;
    app.close()!!;
}

fn void capacity()
{
    gpui::App app;
    app.init()!!;
    Values values;
    values.init(&app)!!;
    Trackers trackers;
    trackers.init(&app)!!;
    Item[64] items;
    foreach (index, &item : items)
    {
        *item = values.new({(int)index})!!;
        item.@update(&app; Read context) { context.notify()!!; }!!;
    }
    Target target = trackers.new({.last = 7})!!;
    target.@update(&app; Write context)
    {
        check(@fault_is(context.set({.last = 8}), gpui::CAPACITY), "Notification exhaustion must be explicit");
        check(context.read()!!.last == 7 && context.revision()!! == 0, "Failed admission cannot commit state/revision");
    }!!;
    (void)app.flush()!!;
    gpui::Subscription[64] subscriptions;
    foreach (&subscription : subscriptions)
    {
        *subscription = observation::observe{Value, Tracker}(&app, items[0], target, &basic_callback)!!;
    }
    check(@fault_is(observation::observe{Value, Tracker}(&app, items[0], target, &basic_callback), gpui::CAPACITY), "Subscription exhaustion must be explicit");
    foreach (&subscription : subscriptions) subscription.cancel()!!;
    foreach (&item : items) item.release()!!;
    target.release()!!;
    trackers.close()!!;
    values.close()!!;
    app.close()!!;
}

fn void run()
{
    scopes();
    observations();
    capacity();
    io::printn("Entity/context checks passed: scopes, alias/clone, expiry, provenance/thread guard, fault cleanup, weak observers, coalescing, deferred work, cancellation, retirement, capacity admission");
}
