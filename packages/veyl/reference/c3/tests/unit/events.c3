module emitted_event_checks;
import gpui @public, gpui::entity, gpui::emission, gpui::event_values, gpui::event_subscription;
import gpui::observation, gpui::globals, gpui::global_observation, ownership, std::io, libc;
struct SourceState { uint value; }
struct Event { uint value; }
struct OtherEvent { uint value; }
struct Settings { uint value; }
struct TargetState { uint count, last; bool again, fail, cancel, replace; }
alias Sources = entity::Store{SourceState};
alias Source = entity::Entity{SourceState};
alias WeakSource = entity::WeakEntity{SourceState};
alias SourceContext = entity::Context{SourceState};
alias Targets = entity::Store{TargetState};
alias Target = entity::Entity{TargetState};
alias TargetContext = entity::Context{TargetState};
alias View = event_values::View{Event};
gpui::Subscription subscription, replacement;
Target late_target;
View escaped;
uint[256] log;
uint log_count;
excuse { EXPECTED_EXIT, INVALID_RESOURCE }
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("EMITTED EVENT CHECK FAILED: %s", message); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch err = #expression) return err == expected;
    return false;
}
fn void emit(Source source, gpui::App* app, uint value)
{
    source.@update(app; SourceContext context) { emission::emit{SourceState, Event}(context, {value})!!; }!!;
}
fn void? receive(WeakSource source, View event, TargetContext context)
{
    gpui::App* app = context.app()!;
    check(@fault_is(app.flush(), gpui::REENTRANT_FLUSH) && @fault_is(app.discard_events(), gpui::REENTRANT_FLUSH),
        "Event callback cannot recursively flush or discard its batch");
    Event value = event.read()!; escaped = event;
    event_values::View{OtherEvent} wrong = {event.token};
    check(@fault_is(wrong.read(), gpui::STALE_EVENT), "Wrong typed event view rejects before cast");
    TargetState state = context.read()!;
    state.count++; state.last = value.value;
    bool again = state.again; bool fail = state.fail; bool cancel = state.cancel; bool replace = state.replace;
    state.again = state.fail = state.cancel = state.replace = false; context.set(state)!;
    log[log_count++] = value.value;
    if (cancel) subscription.cancel()!;
    if (replace)
    {
        replacement.cancel()!;
        Source live = source.upgrade()!; defer live.release()!!;
        replacement = event_subscription::subscribe{SourceState, Event, TargetState}(app, live, late_target, &receive)!;
    }
    if (again)
    {
        Source live = source.upgrade()!; defer live.release()!!;
        live.@update(app; SourceContext source_context) { emission::emit{SourceState, Event}(source_context, {99})!; }!;
    }
    if (fail) return EXPECTED_EXIT~;
}
fn void basic()
{
    gpui::App app; app.init()!!; Sources sources; sources.init(&app)!!; Targets targets; targets.init(&app)!!;
    Source source = sources.new({})!!; Source second = sources.new({})!!; Target target = targets.new({})!!;
    emit(source, &app, 1);
    subscription = event_subscription::subscribe{SourceState, Event, TargetState}(&app, source, target, &receive)!!;
    Event value = {2}; SourceContext saved;
    source.@read(&app; SourceContext context)
    {
        check(@fault_is(emission::emit{SourceState, Event}(context, value), gpui::READ_ONLY), "Read context cannot emit");
    }!!;
    source.@update(&app; SourceContext context)
    {
        saved = context; emission::emit{SourceState, Event}(context, value)!!;
        value.value = 999;
        emission::emit{SourceState, OtherEvent}(context, {88})!!;
        emission::emit{SourceState, Event}(context, {3})!!;
        check(@fault_is(app.flush(), gpui::BORROW_CONFLICT), "Active source context defers delivery");
    }!!;
    emit(second, &app, 77);
    check(@fault_is(emission::emit{SourceState, Event}(saved, {4}), gpui::STALE_CONTEXT), "Expired source context cannot emit");
    log_count = 0;
    check(!target.read(&app)!!.count && app.flush()!! == 2 && target.read(&app)!!.count == 2 &&
        log_count == 2 && log[0] == 2 && log[1] == 3, "Distinct copied typed payloads preserve order and source; pre-registration emission is skipped");
    check(@fault_is(escaped.read(), gpui::STALE_EVENT) && !app.current_event && !app.active_scopes && !app.flushing,
        "Escaped event view and delivery scopes expire after dispatch");
    target.@update(&app; TargetContext context) { context.set({.again = true, .fail = true})!!; }!!;
    emit(source, &app, 4); emit(source, &app, 5); log_count = 0;
    check(@fault_is(app.flush(), EXPECTED_EXIT) && log_count == 2 && log[0] == 4 && log[1] == 5 && !app.current_event && !app.active_scopes,
        "Callback failure cleans scopes and still delivers remaining snapshotted events");
    check(app.pending_events_count == 1 && app.flush()!! == 1 && target.read(&app)!!.last == 99,
        "Callback emission waits another flush without being lost on callback fault");
    target.@update(&app; TargetContext context) { TargetState state = context.read()!!; state.cancel = true; context.set(state)!!; }!!;
    emit(source, &app, 6); emit(source, &app, 7); check(app.flush()!! == 1, "Self cancellation stops later events in same batch");
    subscription.cancel()!!; source.release()!!; second.release()!!; target.release()!!; targets.close()!!; sources.close()!!; app.close()!!;
    check(@fault_is(escaped.read(), gpui::APP_CLOSED), "Closed app rejects copied event view");
}
fn void snapshot_and_weak()
{
    gpui::App app; app.init()!!; Sources sources; sources.init(&app)!!; Targets targets; targets.init(&app)!!;
    Source source = sources.new({})!!; Target driver = targets.new({.replace = true})!!;
    Target recipient = targets.new({})!!; late_target = recipient;
    subscription = event_subscription::subscribe{SourceState, Event, TargetState}(&app, source, driver, &receive)!!;
    replacement = event_subscription::subscribe{SourceState, Event, TargetState}(&app, source, recipient, &receive)!!;
    gpui::Subscription stale = replacement;
    emit(source, &app, 10); emit(source, &app, 11); log_count = 0;
    check(app.flush()!! == 2 && !recipient.read(&app)!!.count, "Observer slot replacement cannot join current flush or earlier queued events");
    stale.cancel()!!;
    emit(source, &app, 12); check(app.flush()!! == 2 && recipient.read(&app)!!.last == 12, "Stale cancellation cannot cancel reused registration");
    emit(source, &app, 13); recipient.release()!!; Target reused = targets.new({})!!;
    check(app.flush()!! == 1 && !reused.read(&app)!!.count, "Weak target disposal/reuse cannot redirect event delivery");
    emit(source, &app, 14); source.release()!!; Source next_source = sources.new({})!!;
    check(!app.flush()!!, "Weak emitter disposal cancels delivery while queued payload is drained");
    subscription.cancel()!!; replacement.cancel()!!; late_target = {};
    next_source.release()!!; driver.release()!!; reused.release()!!; sources.close()!!; targets.close()!!; app.close()!!;
}
fn void? changed(WeakSource source, TargetContext context)
{
    (void)source; (void)context; log[log_count++] = 100;
}
fn void? global_changed(TargetContext context) { (void)context; log[log_count++] = 200; }
fn void ordered_effects()
{
    gpui::App app; app.init()!!; Sources sources; sources.init(&app)!!; Targets targets; targets.init(&app)!!;
    Source source = sources.new({})!!; Target target = targets.new({})!!;
    subscription = event_subscription::subscribe{SourceState, Event, TargetState}(&app, source, target, &receive)!!;
    gpui::Subscription entity_sub = observation::observe{SourceState, TargetState}(&app, source, target, &changed)!!;
    gpui::Subscription global_sub = global_observation::observe{Settings, TargetState}(&app, target, &global_changed)!!;
    globals::set{Settings}(&app, {1})!!; emit(source, &app, 1);
    source.@update(&app; SourceContext context) { context.set({1})!!; context.set({2})!!; }!!;
    emit(source, &app, 2); globals::set{Settings}(&app, {2})!!;
    log_count = 0;
    check(app.flush()!! == 4 && log_count == 4 && log[0] == 200 && log[1] == 1 && log[2] == 100 && log[3] == 2,
        "FIFO effects interleave globals/events/entity changes; coalesced changes keep first position");
    emit(source, &app, 3); globals::set{Settings}(&app, {3})!!;
    source.@update(&app; SourceContext context) { context.notify()!!; }!!;
    emit(source, &app, 4); app.discard_events()!!; log_count = 0;
    check(app.flush()!! == 2 && log_count == 2 && log[0] == 200 && log[1] == 100, "Explicit event discard preserves ordered global/entity effects");
    subscription.cancel()!!; entity_sub.cancel()!!; global_sub.cancel()!!;
    source.release()!!; target.release()!!; sources.close()!!; targets.close()!!; app.close()!!;
}
struct Resource { uint id; bool owned; }
alias ResourceView = event_values::View{Resource};
uint[8] strong;
uint drops;
ResourceView expired_resource;
gpui::App* cleanup_app;
fn Resource make(uint id) { strong[id]++; return {id, true}; }
fn void Resource.dispose(&self)
{
    if (!self.owned) return;
    check(strong[self.id] > 0, "Owned event lease disposed exactly once"); strong[self.id]--; self.owned = false; drops++;
    if (cleanup_app)
    {
        check(@fault_is(cleanup_app.flush(), gpui::REENTRANT_FLUSH) || @fault_is(cleanup_app.flush(), gpui::GLOBAL_BUSY), "Event cleanup cannot recursively flush");
        check(@fault_is(cleanup_app.close(), gpui::GLOBAL_BUSY), "Event cleanup cannot recursively close app");
        check(@fault_is(expired_resource.clone_owned(), gpui::STALE_EVENT), "Event view expires before payload disposal");
    }
}
fn Resource? Resource.clone(&self)
{
    if (!self.owned) return INVALID_RESOURCE~;
    return make(self.id);
}
fn void? receive_resource(WeakSource source, ResourceView event, TargetContext context)
{
    (void)source; expired_resource = event;
    Resource clone = event.clone_owned()!;
    gpui::App* saved = cleanup_app; cleanup_app = null; clone.dispose(); cleanup_app = saved;
    TargetState state = context.read()!; state.count++; context.set(state)!;
}
fn void resources_and_limits()
{
    strong = {}; drops = 0;
    gpui::App app; app.init()!!; Sources sources; sources.init(&app)!!; Targets targets; targets.init(&app)!!;
    Source source = sources.new({})!!; Target target = targets.new({})!!;
    subscription = event_subscription::subscribe{SourceState, Resource, TargetState}(&app, source, target, &receive_resource)!!;
    Resource value = make(1);
    source.@update(&app; SourceContext context) { emission::adopt{SourceState, Resource}(context, &value)!!; }!!;
    check(!value.owned && strong[1] == 1 && !drops, "Adopt clears source after admission without retaining");
    cleanup_app = &app;
    check(app.flush()!! == 1 && !strong[1] && drops == 2, "Explicit callback clone and queued payload each dispose once");
    cleanup_app = null;
    value = make(2);
    source.@update(&app; SourceContext context) { emission::adopt{SourceState, Resource}(context, &value)!!; }!!;
    cleanup_app = &app; app.discard_events()!!; cleanup_app = null;
    check(!strong[2] && drops == 3, "Discard disposes queued owned payload without callback");
    for (uint i = 0; i < gpui::LIMIT; i++) emit(source, &app, i);
    value = make(3); ulong serial = app.event_serial;
    source.@update(&app; SourceContext context)
    {
        check(@fault_is(emission::adopt{SourceState, Resource}(context, &value), gpui::CAPACITY) && value.owned && app.event_serial == serial,
            "Full event queue preserves owned source and emission serial");
    }!!;
    app.discard_events()!!;
    app.event_serial = ulong::max;
    source.@update(&app; SourceContext context)
    {
        check(@fault_is(emission::adopt{SourceState, Resource}(context, &value), gpui::GENERATION_EXHAUSTED) && value.owned && !app.pending_events_count,
            "Emission serial exhaustion preserves source and queue");
    }!!;
    app.event_serial = serial; source.@update(&app; SourceContext context) { emission::adopt{SourceState, Resource}(context, &value)!!; }!!;
    ulong generation = app.event_generation; app.event_generation = ulong::max;
    check(@fault_is(app.flush(), gpui::GENERATION_EXHAUSTED) && app.pending_events_count == 1 && strong[3] == 1,
        "Delivery generation exhaustion rejects before draining or disposing payload");
    app.event_generation = generation;
    uint effects = app.effect_count; app.effect_count++;
    check(@fault_is(app.flush(), gpui::INVALID_EFFECT) && app.pending_events_count == 1 && strong[3] == 1 && !app.flushing,
        "Malformed journal rejects atomically before payload ownership changes");
    app.effect_count = effects; (void)app.flush()!!;
    check(!strong[3], "Restored queue still delivers and disposes admitted payload");
    value = make(4); source.@update(&app; SourceContext context) { emission::adopt{SourceState, Resource}(context, &value)!!; }!!;
    source.release()!!; target.release()!!; sources.close()!!; targets.close()!!; cleanup_app = &app;
    app.close()!!; cleanup_app = null;
    check(!strong[4], "App close disposes orphaned queued owned payload");
}
fn void? receive_self(WeakSource source, View event, SourceContext context)
{
    (void)source;
    Event value = event.read()!;
    SourceState state = context.read()!; state.value += value.value; context.set(state)!;
    if (value.value == 1) emission::emit{SourceState, Event}(context, {2})!;
}
struct EntityPayload { Source entity; }
fn void EntityPayload.dispose(&self) { self.entity.release()!!; }
fn void self_and_dependencies()
{
    gpui::App app; app.init()!!; Sources sources; sources.init(&app)!!;
    Source source = sources.new({})!!;
    gpui::Subscription self = event_subscription::subscribe{SourceState, Event, SourceState}(&app, source, source, &receive_self)!!;
    emit(source, &app, 1);
    check(app.flush()!! == 1 && source.read(&app)!!.value == 1 && app.pending_events_count == 1,
        "Self subscription updates its single checked context and can emit deferred follow-up");
    check(app.flush()!! == 1 && source.read(&app)!!.value == 3, "Self-emitted event delivers next flush");
    self.cancel()!!;
    EntityPayload owned = {sources.new({})!!};
    entity::WeakEntity{SourceState} weak = owned.entity.downgrade()!!;
    source.@update(&app; SourceContext context) { emission::adopt{SourceState, EntityPayload}(context, &owned)!!; }!!;
    check(!owned.entity.pin.lease, "Owned entity payload adoption clears source");
    source.release()!!;
    check(@fault_is(sources.close(), ownership::OWNERS_REMAIN) && @fault_is(app.close(), ownership::OWNERS_REMAIN),
        "Explicitly owned event dependency preserves store/app lifetime preconditions");
    app.discard_events()!!;
    check(@fault_is(weak.upgrade(), ownership::STALE_HANDLE), "Discard releases an explicitly owned entity payload");
    sources.close()!!; app.close()!!;
}
fn void? registration_order(WeakSource source, View event, TargetContext context)
{
    (void)source; (void)event; log[log_count++] = context.read()!.last;
}
fn void subscriptions()
{
    gpui::App app; app.init()!!; Sources sources; sources.init(&app)!!; Targets targets; targets.init(&app)!!;
    Source source = sources.new({})!!; Target first = targets.new({.last = 1})!!; Target second = targets.new({.last = 2})!!;
    gpui::Subscription older = event_subscription::subscribe{SourceState, Event, TargetState}(&app, source, first, &registration_order)!!;
    gpui::Subscription middle = event_subscription::subscribe{SourceState, Event, TargetState}(&app, source, second, &registration_order)!!;
    older.cancel()!!;
    gpui::Subscription latest = event_subscription::subscribe{SourceState, Event, TargetState}(&app, source, first, &registration_order)!!;
    emit(source, &app, 1); log_count = 0;
    check(app.flush()!! == 2 && log[0] == 2 && log[1] == 1, "Delivery follows registration order despite lower slot reuse");
    middle.cancel()!!; latest.cancel()!!;
    gpui::Subscription[gpui::LIMIT] registrations;
    foreach (&registration : registrations)
    {
        *registration = event_subscription::subscribe{SourceState, Event, TargetState}(&app, source, first, &registration_order)!!;
    }
    check(@fault_is(event_subscription::subscribe{SourceState, Event, TargetState}(&app, source, first, &registration_order), gpui::CAPACITY),
        "Event subscriptions share checked bounded capacity");
    foreach (&registration : registrations) registration.cancel()!!;
    check(@fault_is(event_subscription::subscribe{SourceState, Event, TargetState}(&app, source, first, null), gpui::INVALID_CALLBACK),
        "Null callback rejects before capture installation");
    app.observer_order = ulong::max;
    check(@fault_is(event_subscription::subscribe{SourceState, Event, TargetState}(&app, source, first, &registration_order), gpui::GENERATION_EXHAUSTED),
        "Exhausted registration order cannot publish a callback");
    source.release()!!; first.release()!!; second.release()!!; sources.close()!!; targets.close()!!; app.close()!!;
}
fn void run()
{
    basic(); snapshot_and_weak(); ordered_effects(); resources_and_limits(); self_and_dependencies(); subscriptions();
    io::printn("Typed event checks passed: distinct copied/owned FIFO payloads, checked source/view scopes, weak subscriptions, mixed effect order, cancellation/reuse, callback fault cleanup, explicit discard and capacity/serial rollback");
}
