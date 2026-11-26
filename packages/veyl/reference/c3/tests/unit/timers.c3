module foreground_timer_checks;
import gpui @public, gpui::entity, gpui::deferred, gpui::deferred_app, gpui::deferred_values, std::io, libc;
ulong tick;
uint clock_reads;
fn ulong clock() { clock_reads++; return tick; }
struct Payload { uint value; bool again, fail; }
alias View = deferred_values::View{Payload};
uint[256] log;
uint log_count;
excuse { EXPECTED_EXIT, INVALID_RESOURCE }
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("FOREGROUND TIMER CHECK FAILED: %s", message); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch err = #expression) return err == expected;
    return false;
}
fn void? callback(View capture, gpui::App* app)
{
    Payload value = capture.read()!; log[log_count++] = value.value;
    check(capture.token.status()!.phase == gpui::DeferredPhase.RUNNING, "Due timer uses checked running delivery scope");
    if (value.again) (void)deferred_app::after{Payload}(app, 0, {.value = value.value + 100}, &callback)!;
    if (value.fail) return EXPECTED_EXIT~;
}
fn void deadlines()
{
    tick = 100; clock_reads = 0; log_count = 0; gpui::App app; app.init(&clock)!!;
    (void)app.take_redraw()!!;
    check(app.timer_wait()!! == uint::max && app.wait_ms()!! == uint::max && !clock_reads, "No timers require no clock read or finite wakeup");
    gpui::Deferred task = deferred_app::after{Payload}(&app, 50, {.value = 1}, &callback)!!;
    check(task.status()!!.phase == gpui::DeferredPhase.WAITING && task.status()!!.has_deadline && task.status()!!.deadline_ms == 150 &&
        !app.needs_work()!! && !app.effect_count && !app.pending_deferred_count, "Future timer owns a waiting slot without ready work or redraw spin");
    check(app.timer_wait()!! == 50 && app.wait_ms(20)!! == 20 && app.wait_ms(80)!! == 50 && !app.wait_ms(0)!! && !log_count,
        "Wait combines timer/external deadlines without running callbacks");
    tick = 149;
    check(!app.flush()!! && !log_count && app.timer_wait()!! == 1 && task.status()!!.phase == gpui::DeferredPhase.WAITING, "Timer cannot execute before deadline");
    tick = 150;
    check(app.flush()!! == 1 && log_count == 1 && log[0] == 1 && task.status()!!.phase == gpui::DeferredPhase.COMPLETE &&
        task.status()!!.deadline_ms == 150, "Exact deadline promotes and executes once with copied terminal deadline");
    check(!app.flush()!! && app.timer_wait()!! == uint::max, "Completed timer has no repeat or residual wait");
    gpui::Deferred zero = deferred_app::after{Payload}(&app, 0, {.value = 2, .again = true}, &callback)!!;
    check(zero.status()!!.phase == gpui::DeferredPhase.WAITING && !app.timer_wait()!! && log_count == 1, "Zero delay is eligible next flush and never inline");
    check(app.flush()!! == 1 && log_count == 2 && log[1] == 2 && !app.pending_deferred_count && !app.timer_wait()!!,
        "Callback-created zero timer remains waiting for next batch");
    check(app.flush()!! == 1 && log_count == 3 && log[2] == 102, "Callback-created timer executes on following flush");
    gpui::Deferred past = deferred_app::at{Payload}(&app, 0, {.value = 3}, &callback)!!;
    check(past.status()!!.has_deadline && !past.status()!!.deadline_ms && app.flush()!! == 1 && log[3] == 3, "Past/zero absolute deadline remains distinct from no deadline");
    app.close()!!;
}
fn void order_and_reset()
{
    tick = 0; log_count = 0; gpui::App app; app.init(&clock)!!;
    (void)deferred_app::at{Payload}(&app, 30, {.value = 3}, &callback)!!;
    (void)deferred_app::at{Payload}(&app, 10, {.value = 1}, &callback)!!;
    (void)deferred_app::at{Payload}(&app, 10, {.value = 2}, &callback)!!;
    (void)deferred_app::schedule{Payload}(&app, {.value = 9}, &callback)!!;
    tick = 100;
    check(app.flush()!! == 4 && log_count == 4 && log[0] == 9 && log[1] == 1 && log[2] == 2 && log[3] == 3,
        "Late pump appends due work after ready effects, ordered by deadline then registration");
    gpui::Deferred first = deferred_app::at{Payload}(&app, 200, {.value = 4}, &callback)!!;
    gpui::Deferred second = deferred_app::at{Payload}(&app, 200, {.value = 5}, &callback)!!;
    first.reschedule_at(200)!!;
    tick = 199;
    check(!app.flush()!! && first.status()!!.deadline_ms == 200, "Reset timer cannot execute early");
    tick = 200; log_count = 0;
    check(app.flush()!! == 2 && log[0] == 5 && log[1] == 4 && second.status()!!.phase == gpui::DeferredPhase.COMPLETE,
        "Waiting reset retains handle and takes a new registration position for deadline ties");
    check(@fault_is(first.reschedule_after(1), gpui::TIMER_NOT_WAITING), "Ready/completed timer cannot rewrite an effect batch");
    gpui::Deferred next = deferred_app::after{Payload}(&app, 10, {.value = 6}, &callback)!!;
    check(@fault_is(first.reschedule_at(0), gpui::STALE_DEFERRED) && next.status()!!.deadline_ms == 210, "Stale timer reset cannot redirect reused slot");
    next.reschedule_after(20)!!;
    check(next.status()!!.deadline_ms == 220, "Relative reset uses current injected clock"); next.cancel()!!;
    (void)deferred_app::at{Payload}(&app, 200, {.value = 7, .fail = true}, &callback)!!;
    gpui::Deferred following = deferred_app::at{Payload}(&app, 200, {.value = 8}, &callback)!!; log_count = 0;
    check(@fault_is(app.flush(), EXPECTED_EXIT) && log_count == 2 && log[0] == 7 && log[1] == 8 && following.status()!!.phase == gpui::DeferredPhase.COMPLETE && !app.flushing,
        "Failing timer does not starve remaining due callbacks or leak flush guard");
    app.close()!!;
}
struct Resource { bool owned; }
alias ResourceView = deferred_values::View{Resource};
uint strong, drops, clones;
fn Resource make() { strong++; return {true}; }
fn void Resource.dispose(&self) { if (self.owned) { check(strong > 0, "Timer resource ownership disposed once"); strong--; drops++; self.owned = false; } }
fn Resource? Resource.clone(&self) { if (!self.owned) return INVALID_RESOURCE~; clones++; return make(); }
fn void? resource_callback(ResourceView capture, gpui::App* app)
{
    (void)app; Resource copy = capture.clone_owned()!; copy.dispose();
}
struct State { uint count; }
alias States = entity::Store{State};
alias Item = entity::Entity{State};
fn void? target_callback(ResourceView capture, entity::Context{State} context)
{
    Resource copy = capture.clone_owned()!; copy.dispose();
    State state = context.read()!; state.count++; context.set(state)!;
}
fn void ownership_and_failure()
{
    strong = drops = clones = 0; tick = 500;
    gpui::App app; app.init(&clock)!!; Resource source = make();
    gpui::Deferred timer = deferred_app::adopt_after{Resource}(&app, 300, &source, &resource_callback)!!;
    check(!source.owned && strong == 1 && !clones && timer.status()!!.deadline_ms == 800, "Waiting timer explicitly owns capture without cloning");
    source = make(); tick = 499; ulong order = app.timer_order;
    check(@fault_is(deferred_app::adopt_after{Resource}(&app, 1, &source, &resource_callback), gpui::INVALID_TIMER_CLOCK) && source.owned && app.timer_order == order,
        "Backward clock rejects admission before clearing source or publishing order");
    check(@fault_is(timer.reschedule_after(100), gpui::INVALID_TIMER_CLOCK) && timer.status()!!.deadline_ms == 800 && app.timer_order == order,
        "Backward reset preserves deadline and capture");
    (void)deferred_app::schedule{Payload}(&app, {.value = 10}, &callback)!!; uint effects = app.effect_count;
    check(@fault_is(app.flush(), gpui::INVALID_TIMER_CLOCK) && app.effect_count == effects && timer.status()!!.phase == gpui::DeferredPhase.WAITING && strong == 2,
        "Invalid timer clock rejects before draining unrelated ready effects or disposing captures");
    check(@fault_is(app.timer_wait(), gpui::INVALID_TIMER_CLOCK), "Wait query rejects backward clock");
    timer.cancel()!!;
    check(strong == 1 && app.flush()!! == 1, "Cancellation releases waiting ownership even when the clock is invalid");
    tick = 500; source.dispose();
    source = make(); timer = deferred_app::adopt_at{Resource}(&app, 700, &source, &resource_callback)!!;
    timer.reschedule_after(400)!!;
    check(!clones && strong == 1 && timer.status()!!.deadline_ms == 900, "Reset retains owned capture without a hidden clone");
    tick = 899; check(!app.flush()!! && strong == 1, "Owned capture stays live while waiting");
    tick = 900; check(app.flush()!! == 1 && !strong && clones == 1, "Owned due callback and explicit clone dispose independently");
    source = make(); timer = deferred_app::adopt_at{Resource}(&app, 901, &source, &resource_callback)!!;
    tick = 901; effects = app.effect_count; app.effect_count++;
    ulong sampled = app.timer_clock;
    check(@fault_is(app.flush(), gpui::INVALID_EFFECT) && timer.status()!!.phase == gpui::DeferredPhase.WAITING && strong == 1 && app.timer_clock == sampled,
        "Malformed effect journal rejects before timer promotion or clock publication");
    app.effect_count = effects; check(app.flush()!! == 1 && !strong, "Restored journal retains admitted timer ownership");
    app.close()!!;
}
fn void wait_bounds()
{
    tick = 0; gpui::App app; app.init(&clock)!!; (void)app.take_redraw()!!;
    gpui::Deferred timer = deferred_app::at{Payload}(&app, ulong::max, {.value = 1}, &callback)!!;
    check(app.timer_wait()!! == uint::max - 1 && app.wait_ms(17)!! == 17, "Long finite timer never becomes native indefinite sentinel");
    timer.reschedule_at((ulong)uint::max)!!;
    check(app.timer_wait()!! == uint::max - 1, "Exact native sentinel-sized duration stays finite"); timer.cancel()!!;
    check(app.wait_ms()!! == uint::max, "Cancelling last waiting timer restores indefinite idle wait");
    app.close()!!;
    tick = ulong::max - 3; gpui::App edge; edge.init(&clock)!!;
    Resource source = make();
    check(@fault_is(deferred_app::adopt_after{Resource}(&edge, 4, &source, &resource_callback), gpui::TIMER_OVERFLOW) && source.owned && !edge.timer_order && !edge.timer_clock_started,
        "Delay overflow preserves source and scheduler clock/order state");
    timer = deferred_app::adopt_after{Resource}(&edge, 3, &source, &resource_callback)!!;
    check(timer.status()!!.deadline_ms == ulong::max && edge.timer_wait()!! == 3, "Maximum absolute deadline is representable");
    tick = ulong::max; check(edge.flush()!! == 1 && !strong, "Maximum deadline executes without overflow"); edge.close()!!;
}
fn void target_and_capacity()
{
    strong = drops = clones = 0; tick = 100;
    gpui::App app; app.init(&clock)!!; States states; states.init(&app)!!; Item target = states.new({})!!;
    Resource source = make(); gpui::Deferred timer = deferred::adopt_after{State, Resource}(&app, target, 10, &source, &target_callback)!!;
    target.release()!!;
    check(!strong && timer.status()!!.phase == gpui::DeferredPhase.CANCELLED && app.timer_wait()!! == uint::max,
        "Weak target retirement cancels future timer immediately without a ready marker");
    Item replacement = states.new({})!!; tick = 1000;
    check(!app.flush()!! && !replacement.read(&app)!!.count, "Reused weak target receives no cancelled timer callback");
    source = make(); timer = deferred::adopt_at{State, Resource}(&app, replacement, 1001, &source, &target_callback)!!;
    tick = 1001;
    check(app.flush()!! == 1 && replacement.read(&app)!!.count == 1 && !strong, "Typed due timer updates target through checked context");
    replacement.release()!!; states.close()!!; (void)app.flush()!!; (void)app.take_redraw()!!;
    gpui::Deferred[gpui::LIMIT] timers;
    foreach (&entry : timers) *entry = deferred_app::after{Payload}(&app, 1000, {}, &callback)!!;
    check(!app.needs_work()!! && !app.effect_count && !app.pending_deferred_count, "Full waiting registry does not manufacture runnable work");
    source = make(); ulong order = app.timer_order; ulong last = app.timer_clock;
    check(@fault_is(deferred_app::adopt_after{Resource}(&app, 1, &source, &resource_callback), gpui::CAPACITY) && source.owned && app.timer_order == order && app.timer_clock == last,
        "Full waiting registry preserves owned source and scheduler metadata");
    timers[0].cancel()!!;
    timer = deferred_app::adopt_after{Resource}(&app, 1, &source, &resource_callback)!!;
    check(!source.owned && timer.status()!!.phase == gpui::DeferredPhase.WAITING, "Waiting cancellation immediately returns registration capacity");
    app.discard_deferred()!!;
    check(!strong && app.timer_wait()!! == uint::max && !app.effect_count, "Explicit discard releases every waiting capture");
    app.timer_order = ulong::max; source = make();
    check(@fault_is(deferred_app::adopt_after{Resource}(&app, 1, &source, &resource_callback), gpui::GENERATION_EXHAUSTED) && source.owned,
        "Timer registration order exhaustion preserves source");
    (void)deferred_app::schedule{Payload}(&app, {}, &callback)!!;
    check(app.flush()!! == 1, "Timer order exhaustion does not disable ordinary deferred work");
    source.dispose(); source = make(); app.timer_order = 1000;
    (void)deferred_app::adopt_after{Resource}(&app, 2000, &source, &resource_callback)!!;
    app.close()!!; check(!strong, "App shutdown cancels and disposes waiting capture");
}
fn void run()
{
    deadlines(); order_and_reset(); ownership_and_failure(); wait_bounds(); target_and_capacity();
    io::printn("Foreground timer checks passed: no-early execution, deadline/tie/FIFO ordering, zero/late/next-batch scheduling, checked reset/cancel/ownership, finite wait bounds and atomic clock/overflow/capacity rollback");
}
