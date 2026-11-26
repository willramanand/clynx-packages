module session_local_checks;
import gpui @public, gpui::session_local @public, gpui::session_state @public, gpui::background @public, gpui::tasks;
import background_future_checks, background_timer_checks, platform, platform::wake @public, std::thread, std::atomic, std::io, libc;
alias Task = tasks::Task{uint};
uint main_thread, local_created, local_drops, seed_main_drops, seed_worker_drops;
gpui::App* test_app;
excuse { INIT_FAILURE, CLONE_FAILURE }
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("SESSION LOCAL CHECK FAILED: %s", message); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch err = #expression) return err == expected;
    return false;
}
struct Seed { uint* value; uint thread; bool guarded; }
fn Seed make_seed(uint value, bool guarded = false)
{
    uint* data = mem::new(uint); *data = value; return {data, platform::thread_id(), guarded};
}
fn Seed? Seed.clone(&self)
{
    Resource empty;
    check(@fault_is(saved_init.adopt(&empty), gpui::BORROW_CONFLICT), "Seed clone cannot reentrantly install local state");
    return make_seed(*self.value);
}
fn void Seed.dispose(&self)
{
    if (!self.value) return;
    check(platform::thread_id() == self.thread, "Explicit seed clone/source cleanup retains its owning thread");
    if (self.thread == main_thread)
    {
        seed_main_drops++;
        if (self.guarded) check(@fault_is(test_app.close(), gpui::GLOBAL_BUSY), "Accepted seed cleanup blocks recursive app teardown");
    }
    else { (void)atomic::fetch_add(&seed_worker_drops, (uint)1); }
    mem::free(self.value); *self = {};
}
struct Resource { uint* value; uint thread; }
alias Init = session_local::Initializer{Seed,Resource};
alias Local = session_state::Context{Resource};
alias Worker = background::Context{uint,uint};
Init saved_init;
Local saved_local;
Worker saved_worker;
bool reentrant, fail_clone;
bool teardown_after_callback;
uint returned, skipped_calls;
fn Resource make_resource(uint value)
{
    check(platform::thread_id() != main_thread, "Thread-bound state constructs on worker");
    Resource resource = {mem::new(uint), platform::thread_id()}; *resource.value = value;
    (void)atomic::fetch_add(&local_created, (uint)1); return resource;
}
fn void blocked_mutation()
{
    Resource empty;
    check(@fault_is(saved_local.take(), gpui::BORROW_CONFLICT), "Local cleanup/clone cannot take current state");
    check(@fault_is(saved_local.adopt(&empty), gpui::BORROW_CONFLICT), "Local cleanup/clone cannot adopt reentrantly");
    check(@fault_is(saved_worker.set(5), gpui::BORROW_CONFLICT), "Local cleanup/clone cannot mutate job input");
    check(@fault_is(saved_worker.complete(5), gpui::BORROW_CONFLICT), "Local cleanup/clone cannot publish job result");
    check(@fault_is(saved_worker.sleep_for(1), gpui::BORROW_CONFLICT), "Local cleanup/clone cannot mutate timer");
}
fn Resource? Resource.clone(&self)
{
    check(platform::thread_id() == self.thread, "Local clone stays on dedicated worker");
    if (reentrant) blocked_mutation();
    if (fail_clone) return CLONE_FAILURE~;
    return make_resource(*self.value);
}
fn void Resource.dispose(&self)
{
    if (!self.value) return;
    check(platform::thread_id() == self.thread && self.thread != main_thread, "Local resource disposes on its construction thread");
    if (reentrant) blocked_mutation();
    if (gpui::initializing_session)
    {
        Resource empty;
        check(@fault_is(saved_init.adopt(&empty), gpui::BORROW_CONFLICT), "Initializer replacement cleanup cannot mutate local state");
    }
    if (!gpui::initializing_session && !gpui::current_background)
    {
        if (teardown_after_callback) check(returned == 1, "Local teardown waits for active callback to return");
        check(@fault_is(session_local::access{Seed,Resource}(saved_init), gpui::STALE_SESSION_INIT), "Initializer scope expires before teardown");
        if (saved_local.token.poll) check(@fault_is(session_state::access{Resource}(saved_local), gpui::STALE_BACKGROUND), "Local job scope expires before worker teardown");
    }
    (void)atomic::fetch_add(&local_drops, (uint)1); mem::free(self.value); *self = {};
}
fn void? initialize(Init context)
{
    saved_init = context;
    session_local::Initializer{uint,Resource} wrong_seed = {context.token};
    check(@fault_is(wrong_seed.seed(), gpui::SESSION_LOCAL_TYPE), "Initializer seed type rejects before payload cast");
    session_local::Initializer{Seed,uint} wrong_local = {context.token};
    check(@fault_is(wrong_local.set(1), gpui::SESSION_LOCAL_TYPE), "Initializer local type rejects before mutation");
    Seed copy = context.clone_seed()!;
    Resource local = make_resource(*copy.value); copy.dispose();
    context.adopt(&local)!; check(!local.value, "Worker initializer adopts resource explicitly");
    session_local::Capture{Seed,Resource}* capture = session_local::access{Seed,Resource}(context)!.setup.capture;
    Resource replaced = make_resource(*capture.local.value); context.adopt(&replaced)!;
}
fn void? partial_failure(Init context)
{
    saved_init = context; Resource value = make_resource(9); context.adopt(&value)!; return INIT_FAILURE~;
}
fn void? before_failure(Init context) { saved_init = context; return INIT_FAILURE~; }
fn void? no_state(Init context) { saved_init = context; }
fn void? after_failed_scope(Init context)
{
    Init old = saved_init; old.token.thread = platform::thread_id(); // Simulate OS thread-ID reuse.
    check(@fault_is(session_local::access{Seed,Resource}(old), gpui::STALE_SESSION_INIT), "Failed startup cannot reuse exposed initializer generation");
    initialize(context)!;
}
fn void? use(Worker worker)
{
    if (saved_local.token.poll)
    {
        if (catch err = session_state::access{Resource}(saved_local)) { check(err == gpui::STALE_BACKGROUND || err == gpui::WRONG_THREAD, "Previous local scope expires before another callback"); }
        else { check(false, "Old local scope must not remain valid"); }
    }
    Local local = session_state::current{Resource}(worker.token)!;
    check(@fault_is(session_state::current{ulong}(worker.token), gpui::SESSION_LOCAL_TYPE), "Local type mismatch rejects before cast");
    check(@fault_is(session_local::access{Seed,Resource}(saved_init), gpui::STALE_SESSION_INIT), "Initializer is unavailable during later jobs");
    saved_local = local; saved_worker = worker;
    Resource* data = session_state::access{Resource}(local)!.setup.local;
    check(data.thread == platform::thread_id(), "Local state accessed on owning session thread");
    if (!worker.read()!)
    {
        reentrant = true; fail_clone = true;
        check(@fault_is(local.clone_owned(), CLONE_FAILURE), "Explicit local clone fault propagates");
        fail_clone = false; Resource copied = local.clone_owned()!;
        reentrant = false; copied.dispose();
        Resource changed = make_resource(*data.value + 1); reentrant = true;
        local.adopt(&changed)!; reentrant = false;
        check(!changed.value, "Local replacement consumes caller source");
        Resource taken = local.take()!;
        check(@fault_is(session_state::access{Resource}(local), gpui::SESSION_LOCAL_UNINITIALIZED), "Explicit take leaves observable uninitialized local");
        local.adopt(&taken)!;
        check(!taken.value, "Local re-adoption restores explicit ownership");
    }
    data = session_state::access{Resource}(local)!.setup.local;
    check(@fault_is(local.adopt(data), gpui::TASK_ALIAS), "Local exact source alias rejects");
    worker.complete(*data.value)!;
}
fn void? unavailable(Worker worker)
{
    check(@fault_is(session_state::current{Resource}(worker.token), gpui::SESSION_LOCAL_UNAVAILABLE), "Unmanaged/shared work cannot access a managed local");
    worker.complete(1)!;
}
struct Gate { wake::Signal entered; }
fn void? hold(background::Context{Gate*,uint} worker)
{
    Gate* gate = worker.read()!; Local local = session_state::current{Resource}(worker.token)!; saved_local = local;
    Resource* resource = session_state::access{Resource}(local)!.setup.local;
    gate.entered.set()!;
    while (!worker.cancelled()!) thread::yield();
    check(resource.value && resource.thread == platform::thread_id(), "Running cancellation preserves local resource");
    returned = 1; worker.complete(*resource.value)!;
}
fn void? should_skip(Worker worker) { (void)atomic::fetch_add(&skipped_calls, (uint)1); (void)session_state::current{Resource}(worker.token)!; worker.complete(1)!; }
struct Future { wake::Signal sleeping; uint step; Local previous; }
fn gpui::TaskPoll? future(background::Context{Future*,uint} worker)
{
    Future* state = worker.read()!; Local local = session_state::current{Resource}(worker.token)!;
    if (state.previous.token.poll) check(@fault_is(session_state::access{Resource}(state.previous), gpui::STALE_BACKGROUND), "Local scope expires between same-thread future polls");
    state.previous = local; saved_local = local;
    Resource* resource = session_state::access{Resource}(local)!.setup.local; (*resource.value)++;
    if (!state.step) { state.step = 1; gpui::BackgroundWaker wake = worker.waker()!; (void)wake.wake()!; return gpui::TaskPoll.PENDING; }
    if (state.step == 1) { state.step = 2; worker.sleep_until(200)!; state.sleeping.set()!; return gpui::TaskPoll.PENDING; }
    worker.complete(*resource.value)!; return gpui::TaskPoll.READY;
}
fn void finish(gpui::App* app, Task task) { background_future_checks::finish(app, task); }
fn void? init_scalar(session_local::Initializer{uint,uint} context) { context.set(context.seed()! + 1)!; }
fn void? scalar(Worker worker)
{
    session_state::Context{uint} local = session_state::current{uint}(worker.token)!;
    local.set(local.read()! + 1)!; worker.complete(local.read()!)!;
}
fn void run()
{
    main_thread = platform::thread_id();
    gpui::App* app = mem::new(gpui::App); app.init()!!; test_app = app;
    Seed source = make_seed(5);
    check(@fault_is(session_local::adopt{Seed,Resource}(app, &source, &partial_failure), INIT_FAILURE), "Partial initializer fault returns to caller");
    check(source.value && *source.value == 5 && local_drops == 1 && seed_main_drops == 0, "Partial local disposes before failed open returns; caller seed retained");
    check(!app.background.live_dedicated_leases, "Failed startup publishes no owner lease");
    foreach (session : app.background.sessions) check(!session, "Failed startup publishes no session record");
    gpui::Dedicated session = session_local::adopt{Seed,Resource}(app, &source, &after_failed_scope)!!;
    check(!source.value, "Successful managed open consumes seed only after initialized state exists"); session.release()!!;
    check(local_created == local_drops && seed_main_drops == 1, "Successful worker teardown then main seed cleanup balance");

    source = make_seed(6);
    check(@fault_is(session_local::adopt{Seed,Resource}(app, &source, &before_failure), INIT_FAILURE), "Failure before local construction preserves source");
    check(@fault_is(session_local::adopt{Seed,Resource}(app, &source, &no_state), gpui::SESSION_LOCAL_UNINITIALIZED), "Initializer must install one managed value");
    source.dispose();
    uint before = local_drops;
    source = make_seed(7, true); session = session_local::adopt{Seed,Resource}(app, &source, &initialize)!!;
    before = local_drops;
    check(@fault_is(session_local::access{Seed,Resource}(saved_init), gpui::WRONG_THREAD), "Main thread cannot use saved initializer scope");
    Task task = background::spawn_on{uint,uint}(session, 0, &use)!!; finish(app, task);
    check(task.take_result()!! == 8 && local_drops == before + 2, "Local clone/replacement cleanup is explicit and balanced"); task.release()!!;
    check(@fault_is(session_state::access{Resource}(saved_local), gpui::WRONG_THREAD), "Main thread cannot use local scope");
    task = background::spawn_on{uint,uint}(session, 1, &use)!!; finish(app, task);
    check(task.read_result()!! == 8, "Managed resource persists across jobs");
    session.release()!!;
    check(local_drops == before + 3 && task.read_result()!! == 8 && local_created == local_drops, "Retained local drops on worker before joined release, task output survives"); task.release()!!;
    gpui::Dedicated plain = gpui::open_dedicated(app)!!;
    task = background::spawn_on{uint,uint}(plain, 0, &unavailable)!!; finish(app, task); task.release()!!; plain.release()!!;
    task = background::spawn{uint,uint}(app, 0, &unavailable)!!; finish(app, task); task.release()!!;
    check(local_created == local_drops, "No managed resource remains before app close");
    app.close()!!; mem::free(app); test_app = null;

    app = mem::new(gpui::App); app.init()!!; test_app = app;
    source = make_seed(9, true); session = session_local::adopt{Seed,Resource}(app, &source, &initialize)!!;
    Gate gate = {.entered=wake::open()!!}; before = local_drops; returned = 0; skipped_calls = 0; teardown_after_callback = true;
    Task running = background::spawn_on{Gate*,uint}(session, &gate, &hold)!!;
    check(gate.entered.wait(5000)!!, "Managed local running cancellation enters callback");
    Task pending = background::spawn_on{uint,uint}(session, 1, &should_skip)!!;
    session.cancel()!!;
    check(local_drops == before + 1 && returned == 1 && skipped_calls == 0, "Joined cancellation drops local after active return and skips queued access");
    check(running.status()!!.phase == gpui::TaskPhase.CANCELLED && pending.status()!!.phase == gpui::TaskPhase.CANCELLED, "Managed shutdown preserves cancelled task status");
    teardown_after_callback = false; running.release()!!; pending.release()!!; session.release()!!; gate.entered.close();
    app.close()!!; mem::free(app); test_app = null;

    app = background_timer_checks::fake_app(); test_app = app;
    source = make_seed(10, true); session = session_local::adopt{Seed,Resource}(app, &source, &initialize)!!;
    Future state = {.sleeping=wake::open()!!};
    task = background::spawn_future_on{Future*,uint}(session, &state, &future)!!;
    check(state.sleeping.wait(5000)!!, "Managed local future self-resumes then sleeps"); background_future_checks::dormant(app, task);
    background_timer_checks::advance(app, 200); finish(app, task);
    check(task.read_result()!! == 13, "Same local resource persists through self/timer polls"); session.release()!!;
    check(task.take_result()!! == 13 && local_created == local_drops, "Ready output survives managed teardown with all local resources dropped");
    task.release()!!; state.sleeping.close(); app.close()!!; mem::free(app); test_app = null;
    app = mem::new(gpui::App); app.init()!!;
    session = session_local::open{uint,uint}(app, 20, &init_scalar)!!;
    task = background::spawn_on{uint,uint}(session, 0, &scalar)!!; finish(app, task);
    check(task.take_result()!! == 22, "Plain seed/local open, read and set use copied C3 values");
    task.release()!!; session.release()!!; app.close()!!; mem::free(app);
    io::printn("Session local V95 checks passed: worker init/drop, transactional startup, scoped typed state, explicit ownership and reentrancy guards");
}
