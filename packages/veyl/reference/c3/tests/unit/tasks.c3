module foreground_task_checks;
import gpui @public, gpui::future @public, gpui::tasks, gpui::deferred_app, gpui::deferred_values, ownership, std::io, libc;
struct State { uint step, value; }
alias Task = tasks::Task{uint};
alias Context = future::Context{State, uint};
alias ResultContext = tasks::ResultContext{uint};
Context escaped;
gpui::Waker saved_waker;
ulong tick;
uint polls;
excuse { EXPECTED_EXIT, INVALID_RESOURCE }
fn ulong clock() => tick;
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("FOREGROUND TASK CHECK FAILED: %s", message); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch err = #expression) return err == expected;
    return false;
}
fn gpui::TaskPoll? dormant(Context context)
{
    polls++;
    if (escaped.token.generation) check(@fault_is(escaped.read(), gpui::STALE_POLL), "Previous poll context expires before another poll");
    escaped = context; saved_waker = context.waker()!;
    State state = context.read()!;
    if (!state.step) { state.step++; context.set(state)!; return gpui::TaskPoll.PENDING; }
    context.complete(state.value * 2)!; return gpui::TaskPoll.READY;
}
fn gpui::TaskPoll? self_wake(Context context)
{
    State state = context.read()!; polls++;
    if (!state.step)
    {
        state.step++; context.set(state)!; gpui::Waker waker = context.waker()!;
        check(waker.wake()! && waker.wake()!, "Repeated in-poll wakes are accepted/coalesced");
        return gpui::TaskPoll.PENDING;
    }
    context.complete(state.value)!; return gpui::TaskPoll.READY;
}
fn gpui::TaskPoll? sleeping(Context context)
{
    State state = context.read()!;
    if (!state.step) { state.step++; context.set(state)!; context.sleep_for(10)!; return gpui::TaskPoll.PENDING; }
    context.complete(state.value)!; return gpui::TaskPoll.READY;
}
fn void basic()
{
    escaped = {}; polls = 0; gpui::App app; app.init()!!;
    Task task = future::spawn{State, uint}(&app, {.value = 7}, &dormant)!!;
    Task copied = task; Task retained = task.clone()!!; uint output = 99;
    check(!task.try_read(&output)!! && output == 99 && @fault_is(task.read_result(), gpui::TASK_PENDING), "Pending result read preserves caller output");
    check(app.flush()!! == 1 && polls == 1 && !task.is_finished()!! && @fault_is(escaped.read(), gpui::STALE_POLL), "Pending future is polled once and its context expires");
    check(@fault_is(app.close(), ownership::OWNERS_REMAIN), "App cannot close while task leases exist");
    task.release()!!;
    check(@fault_is(copied.status(), gpui::STALE_TASK) && !retained.is_finished()!!, "Task assignment aliases lease while explicit clone keeps work alive");
    check(saved_waker.wake()!! && saved_waker.wake()!! && app.pending_tasks_count == 1, "External wakes coalesce into one pending task effect");
    check(app.flush()!! == 1 && retained.read_result()!! == 14 && retained.is_finished()!! && !saved_waker.wake()!!, "Woken task retains its typed result and terminal waker is inert");
    check(retained.take_result()!! == 14 && @fault_is(retained.take_result(), gpui::RESULT_TAKEN), "Result has one explicit take across all task leases");
    retained.release()!!;
    Task next = tasks::ready{uint}(&app, 23)!!;
    check(!saved_waker.wake()!! && next.read_result()!! == 23, "Old waker cannot redirect a reused task slot"); next.release()!!;
    polls = 0; task = future::spawn{State, uint}(&app, {.value = 8}, &self_wake)!!;
    check(app.flush()!! == 1 && polls == 1 && app.pending_tasks_count == 1 && !task.is_finished()!!, "In-poll wake queues only the next batch");
    check(app.flush()!! == 1 && polls == 2 && task.read_result()!! == 8, "Next-batch self wake resumes and completes"); task.release()!!;
    task = future::spawn{State, uint}(&app, {}, &dormant)!!; gpui::Waker dead = task.waker()!!;
    task.release()!!;
    check(!app.flush()!! && !dead.wake()!!, "Last nondetached release cancels unpolled work and drains its marker");
    app.close()!!;
}
fn void timers()
{
    tick = 100; gpui::App app; app.init(&clock)!!;
    Task task = future::spawn{State, uint}(&app, {.value = 41}, &sleeping)!!;
    check(app.flush()!! == 1 && app.timer_wait()!! == 10 && !task.is_finished()!!, "Pending future retains timer wake registration");
    tick = 109; check(!app.flush()!! && !task.is_finished()!!, "Future timer cannot wake early");
    tick = 110;
    check(app.flush()!! == 1 && app.pending_tasks_count == 1 && !task.is_finished()!!, "Timer wakes task for next foreground batch");
    check(app.flush()!! == 1 && task.read_result()!! == 41 && app.timer_wait()!! == uint::max, "Timer-woken poll completes and retires its wake timer"); task.release()!!;
    task = future::spawn{State, uint}(&app, {}, &sleeping)!!; (void)app.flush()!!;
    task.cancel()!!;
    check(task.status()!!.phase == gpui::TaskPhase.CANCELLED && app.timer_wait()!! == uint::max && @fault_is(task.read_result(), gpui::TASK_CANCELLED), "Task cancellation retires waiting timer and returns terminal cancellation");
    task.release()!!; app.close()!!;
}
struct Parent { Task child; }
fn void Parent.dispose(&self) { if (self.child.token.app) self.child.release()!!; }
fn Parent? Parent.clone(&self) => {self.child.clone()!};
fn gpui::TaskPoll? join_child(future::Context{Parent, uint} context)
{
    Parent state = context.clone_owned()!; defer state.dispose();
    if (!state.child.is_finished()!)
    {
        (void)state.child.register_waker(context.waker()!)!;
        return gpui::TaskPoll.PENDING;
    }
    context.complete(state.child.read_result()! + 1)!; return gpui::TaskPoll.READY;
}
fn void dependencies()
{
    escaped = {}; gpui::App app; app.init()!!;
    Task child = future::spawn{State, uint}(&app, {.value = 7}, &dormant)!!;
    gpui::Waker child_waker = child.waker()!!; Parent state = {child.take()};
    Task parent = future::adopt{Parent, uint}(&app, &state, &join_child)!!;
    check(!state.child.token.app && app.flush()!! == 2 && !parent.is_finished()!!, "Parent adopts child task ownership and registers a weak dependency wake");
    (void)child_waker.wake()!!;
    check(app.flush()!! == 1 && app.pending_tasks_count == 1 && !parent.is_finished()!!, "Child completion queues dependent parent once");
    check(app.flush()!! == 1 && parent.read_result()!! == 15, "Dependent future reads child output and produces its own result"); parent.release()!!;
    escaped = {}; child = future::spawn{State, uint}(&app, {}, &dormant)!!;
    Task cancel_child = child.clone()!!; state = {child.take()}; parent = future::adopt{Parent, uint}(&app, &state, &join_child)!!;
    (void)app.flush()!!; cancel_child.cancel()!!;
    check(app.flush()!! == 1 && parent.status()!!.phase == gpui::TaskPhase.FAILED && parent.status()!!.error == gpui::TASK_CANCELLED,
        "Cancellation wakes dependents and stores propagated future error without failing the app flush");
    check(@fault_is(parent.read_result(), gpui::TASK_CANCELLED), "Failed future returns retained error from result access");
    cancel_child.release()!!; parent.release()!!; app.close()!!;
}
struct Resource { bool owned; }
alias OwnedTask = tasks::Task{Resource};
uint strong, drops;
OwnedTask release_during_clone;
bool release_clone_owner;
fn Resource make() { strong++; return {true}; }
fn void Resource.dispose(&self) { if (self.owned) { check(strong > 0, "Task resource disposed once per explicit lease"); strong--; drops++; self.owned = false; } }
fn Resource? Resource.clone(&self)
{
    if (!self.owned) return INVALID_RESOURCE~;
    Resource result = make();
    if (release_clone_owner) { release_clone_owner = false; release_during_clone.release()!!; }
    return result;
}
fn gpui::TaskPoll? transfer(future::Context{Resource, Resource} context)
{
    Resource value = context.take_state()!; context.complete_adopt(&value)!; return gpui::TaskPoll.READY;
}
fn gpui::TaskPoll? stage_fail(future::Context{Resource, Resource} context)
{
    Resource value = context.take_state()!; context.complete_adopt(&value)!; return EXPECTED_EXIT~;
}
fn gpui::TaskPoll? replace_state(future::Context{Resource, Resource} context)
{
    Resource* installed = future::access{Resource, Resource}(context)!.state;
    check(@fault_is(context.adopt_state(installed), gpui::TASK_ALIAS) && @fault_is(context.complete_adopt(installed), gpui::TASK_ALIAS) && installed.owned,
        "Owned input cannot be copy-adopted over itself or into output");
    Resource independent = context.clone_owned()!; defer independent.dispose();
    Resource next = make(); context.adopt_state(&next)!;
    check(!next.owned, "Explicit state replacement clears admitted source");
    Resource output = context.take_state()!; context.complete_adopt(&output)!;
    next = make();
    check(@fault_is(context.complete_adopt(&next), gpui::RESULT_ALREADY_SET) && next.owned, "Duplicate completion preserves new owned source and staged result"); next.dispose();
    return gpui::TaskPoll.READY;
}
OwnedTask cancel_during_poll;
fn gpui::TaskPoll? stage_cancel(future::Context{Resource, Resource} context)
{
    cancel_during_poll.cancel()!;
    check(context.cancelled()!, "Cancellation is visible while poll resources remain pinned");
    Resource value = context.take_state()!; context.complete_adopt(&value)!; return gpui::TaskPoll.READY;
}
fn void resources()
{
    strong = drops = 0; gpui::App app; app.init()!!;
    Resource state = make(); OwnedTask task = future::adopt{Resource, Resource}(&app, &state, &transfer)!!;
    check(!state.owned && strong == 1 && app.flush()!! == 1 && strong == 1, "Adopted future state transfers explicitly into retained result");
    tasks::ResultContext{Resource} saved;
    task.@read_result(; tasks::ResultContext{Resource} context)
    {
        saved = context;
        check(@fault_is(task.take_result(), gpui::BORROW_CONFLICT), "Borrowed result cannot be taken or destroyed");
        Resource copy = context.clone_owned()!!; check(strong == 2, "Scoped result clone is independent ownership"); copy.dispose();
    }!!;
    check(@fault_is(saved.clone_owned(), gpui::STALE_CONTEXT), "Escaped result context expires after scope");
    Resource result = task.take_result()!!; check(result.owned && strong == 1, "Result take transfers ownership without disposal");
    task.release()!!; result.dispose(); check(!strong && drops == 2, "Explicit result and clone each dispose once");
    state = make(); task = future::adopt{Resource, Resource}(&app, &state, &replace_state)!!;
    check(app.flush()!! == 1 && strong == 1, "State replacement/clone cleanup preserves exactly the staged result owner");
    result = task.take_result()!!; task.release()!!; result.dispose(); check(!strong, "Replacement result transfers and disposes normally");
    state = make(); task = future::adopt{Resource, Resource}(&app, &state, &stage_fail)!!;
    check(app.flush()!! == 1 && !strong && task.status()!!.phase == gpui::TaskPhase.FAILED && task.status()!!.error == EXPECTED_EXIT,
        "Fault after staged completion drops output and input ownership once"); task.release()!!;
    state = make(); cancel_during_poll = future::adopt{Resource, Resource}(&app, &state, &stage_cancel)!!;
    check(app.flush()!! == 1 && !strong && cancel_during_poll.status()!!.phase == gpui::TaskPhase.CANCELLED,
        "Running cancellation retains poll state then discards staged output on return"); cancel_during_poll.release()!!;
    state = make(); task = future::adopt{Resource, Resource}(&app, &state, &transfer)!!; gpui::Waker weak = task.waker()!!; task.detach()!!;
    check(!task.token.app && app.flush()!! == 1 && !strong && !weak.wake()!!, "Detached completion runs and drops unclaimed owned output");
    result = make(); release_during_clone = tasks::ready_adopt{Resource}(&app, &result)!!; release_clone_owner = true;
    Resource independent = release_during_clone.clone_result()!!;
    check(!release_during_clone.token.app && strong == 1 && independent.owned, "Result scope pin survives owner release inside explicit clone"); independent.dispose();
    Resource empty; task = tasks::ready_adopt{Resource}(&app, &empty)!!;
    check(@fault_is(task.clone_result(), INVALID_RESOURCE) && !app.active_scopes && app.tasks.live_leases == 1 && task.status()!!.phase == gpui::TaskPhase.READY,
        "Faulting explicit result clone releases its scope/lease pins and preserves ready state"); task.release()!!;
    app.close()!!;
}
fn gpui::TaskPoll? invalid_ready(Context context) { (void)context; return gpui::TaskPoll.READY; }
fn gpui::TaskPoll? invalid_pending(Context context) { context.complete(7)!; return gpui::TaskPoll.PENDING; }
fn void results_and_capacity()
{
    gpui::App app; app.init()!!; Task task = tasks::ready{uint}(&app, 42)!!; ResultContext escaped_result;
    task.@read_result(; ResultContext context)
    {
        escaped_result = context; task.release()!!;
        check(context.read()!! == 42 && @fault_is(app.close(), ownership::OWNERS_REMAIN), "Result scope independently pins task after owner release");
    }!!;
    check(@fault_is(escaped_result.read(), gpui::STALE_CONTEXT), "Final result pin retires context before slot reuse");
    task = future::spawn{State, uint}(&app, {}, &invalid_ready)!!; (void)app.flush()!!;
    check(task.status()!!.error == gpui::INVALID_POLL, "Ready without output becomes retained task failure"); task.release()!!;
    task = future::spawn{State, uint}(&app, {}, &invalid_pending)!!; (void)app.flush()!!;
    check(task.status()!!.error == gpui::INVALID_POLL, "Pending with staged output is rejected and cleaned"); task.release()!!;
    Task[gpui::LIMIT] full;
    foreach (&entry : full) *entry = tasks::ready{uint}(&app, 1)!!;
    Resource state = make();
    check(@fault_is(future::adopt{Resource, Resource}(&app, &state, &transfer), gpui::CAPACITY) && state.owned && strong == 1,
        "Full task records preserve caller-owned future state");
    foreach (&entry : full) entry.release()!!; state.dispose();
    task = tasks::ready{uint}(&app, 7)!!; Task[255] retained;
    foreach (&entry : retained) *entry = task.clone()!!;
    check(@fault_is(task.read_result(), gpui::CAPACITY), "Result borrow requires available checked lease pin");
    state = make(); check(@fault_is(future::adopt{Resource, Resource}(&app, &state, &transfer), gpui::CAPACITY) && state.owned,
        "Full task lease table preserves unadmitted ownership"); state.dispose();
    foreach (&entry : retained) entry.release()!!;
    check(task.read_result()!! == 7, "Result remains readable after lease capacity returns"); task.release()!!;
    app.close()!!;
}
fn void waiters()
{
    escaped = {}; gpui::App app; app.init()!!; Task[20] jobs;
    foreach (&job : jobs) *job = future::spawn{State, uint}(&app, {}, &dormant)!!;
    (void)app.flush()!!;
    Task finished = tasks::ready{uint}(&app, 1)!!;
    check(!jobs[0].register_waker(finished.waker()!!)!!, "Finished target waker cannot consume dependency registration capacity"); finished.release()!!;
    for (uint i = 1; i < 20; i++) (void)jobs[0].register_waker(jobs[i].waker()!!)!!;
    for (uint i = 2; i < 20; i++) (void)jobs[1].register_waker(jobs[i].waker()!!)!!;
    for (uint i = 3; i < 20; i++) (void)jobs[2].register_waker(jobs[i].waker()!!)!!;
    for (uint i = 4; i < 14; i++) (void)jobs[3].register_waker(jobs[i].waker()!!)!!;
    check(@fault_is(jobs[3].register_waker(jobs[14].waker()!!), gpui::CAPACITY) && jobs[0].register_waker(jobs[1].waker()!!)!!,
        "Bounded dependency registrations reject overflow and coalesce duplicates");
    check(@fault_is(jobs[0].register_waker(jobs[0].waker()!!), gpui::TASK_SELF_WAIT), "A task cannot await its own completion");
    app.cancel_tasks()!!;
    check(!app.pending_tasks_count && !app.effect_count, "Bulk cancellation clears dependency-generated task markers");
    foreach (&job : jobs) { check(job.status()!!.phase == gpui::TaskPhase.CANCELLED, "Cancelled dependency state remains observable"); job.release()!!; }
    app.close()!!;
}
fn void generation_and_thread()
{
    gpui::App app; app.init()!!; Task task = future::spawn{State, uint}(&app, {}, &invalid_ready)!!;
    gpui::Waker waker = task.waker()!!;
    app.tasks.slots[waker.slot - 1].poll_generation = ulong::max;
    check(!app.flush()!! && task.status()!!.phase == gpui::TaskPhase.FAILED && task.status()!!.error == gpui::GENERATION_EXHAUSTED,
        "Poll generation exhaustion rejects before invoking future and stores failure");
    uint thread = app.thread; app.thread++;
    check(@fault_is(task.status(), gpui::WRONG_THREAD) && @fault_is(waker.wake(), gpui::WRONG_THREAD), "Task and waker preserve ordinary main-thread runtime checks"); app.thread = thread;
    tasks::Task{int} wrong = {task.token};
    check(@fault_is(wrong.status(), gpui::STALE_TASK), "Wrong typed result rejects before payload access");
    task.release()!!;
    foreach (&slot : app.tasks.slots) slot.generation = ulong::max;
    Resource state = make();
    check(@fault_is(future::adopt{Resource, Resource}(&app, &state, &transfer), gpui::GENERATION_EXHAUSTED) && state.owned,
        "Exhausted task identities preserve unadmitted resource state"); state.dispose();
    app.close()!!;
    check(@fault_is(waker.wake(), gpui::APP_CLOSED), "Closed app rejects copied weak waker without accessing freed registry");
}
fn void run()
{
    basic(); timers(); dependencies(); resources(); results_and_capacity(); waiters(); generation_and_thread();
    io::printn("Foreground task checks passed: checked poll/result scopes, leased ownership, coalesced/timed/dependency wakes, typed retained/taken results, cancellation/detach/fault disposal and record/lease/waiter capacity");
}
