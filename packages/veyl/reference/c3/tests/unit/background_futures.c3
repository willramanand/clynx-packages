module background_future_checks;
import gpui @public, gpui::background @public, gpui::tasks;
import platform, platform::wake @public, std::thread, std::atomic, std::time, std::time::clock, std::io, libc;
alias Task = tasks::Task{uint};
struct State { uint step; Harness* shared; bool gated; }
alias Context = background::Context{State,uint};
struct Harness
{
    wake::Signal first, second, proceed;
    gpui::BackgroundWaker waker;
    Context previous;
    uint active, polls;
}
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("BACKGROUND FUTURE CHECK FAILED: %s", message); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch err = #expression) return err == expected;
    return false;
}
fn void Harness.open(&self) { *self = {}; self.first = wake::open()!!; self.second = wake::open()!!; self.proceed = wake::open()!!; }
fn void Harness.close(&self) { self.first.close(); self.second.close(); self.proceed.close(); }
fn gpui::TaskPoll? poll(Context context)
{
    State state = context.read()!; Harness* shared = state.shared;
    if (context.token.poll > 1)
    {
        Context previous = context; previous.token.poll--;
        check(@fault_is(previous.read(), gpui::STALE_BACKGROUND), "Previous poll generation rejects even on the same worker");
    }
    background::Context{uint,uint} wrong_type = {context.token};
    check(@fault_is(wrong_type.read(), gpui::STALE_BACKGROUND), "Worker context checks state type before access");
    check(atomic::fetch_add(&shared.active, (uint)1) == 0, "Polls of one future never overlap");
    defer (void)atomic::fetch_sub(&shared.active, (uint)1);
    (void)atomic::fetch_add(&shared.polls, (uint)1);
    if (shared.previous.token.poll)
    {
        if (catch err = shared.previous.read()) { check(err == gpui::WRONG_THREAD || err == gpui::STALE_BACKGROUND, "Previous poll context expires before reuse"); }
        else { check(false, "Same job generation alone cannot authorize previous poll"); }
    }
    shared.previous = context;
    if (state.step == 0)
    {
        shared.waker = context.waker()!;
        check(shared.waker.equals(context.waker()!), "Repeated waker query has stable weak identity");
        state.step = 1; context.set(state)!; shared.first.set()!;
        if (!state.gated) { for (uint i = 0; i < 16; i++) check(shared.waker.wake()!, "Self wake accepted while polling"); }
        return gpui::TaskPoll.PENDING;
    }
    if (state.step == 1)
    {
        state.step = 2; context.set(state)!;
        if (state.gated)
        {
            shared.second.set()!; check(shared.proceed.wait(5000)!, "Second poll released within bound");
        }
        else { check(shared.waker.wake()!, "Second self wake accepted"); }
        return gpui::TaskPoll.PENDING;
    }
    context.complete(84)!; return gpui::TaskPoll.READY;
}
fn gpui::BackgroundJob* job_for(Task task) => (gpui::BackgroundJob*)gpui::task_slot(task.token, uint)!!.capture;
fn void dormant(gpui::App* app, Task task)
{
    // Bounded test observation of the synchronized state. Product futures do
    // not spin here: Pending returns its worker to the pool until a wake.
    time::Clock start = clock::now();
    while (true)
    {
        gpui::BackgroundEngine* engine = app.background;
        engine.mx.lock()!!; gpui::BackgroundJob* job = job_for(task);
        bool waiting = !job.running && !job.queued && !job.done; engine.mx.unlock();
        if (waiting) return;
        check((ulong)start.to_now() < 5_000_000_000, "Future becomes dormant within bound"); thread::yield();
    }
}
fn void finish(gpui::App* app, Task task)
{
    for (uint i = 0; i < 8 && !task.is_finished()!!; i++)
    {
        check(app.wait_background(5000)!!, "Future completion wakes app signal"); app.flush()!!;
    }
    check(task.is_finished()!!, "Background future delivers a terminal task");
}
struct Producer { gpui::BackgroundWaker waker; uint accepted, rejected; }
fn int produce(void* value)
{
    Producer* producer = value;
    for (uint i = 0; i < 100; i++)
    {
        if (producer.waker.wake()!!) { producer.accepted++; }
        else { producer.rejected++; }
    }
    return 0;
}
fn gpui::TaskPoll? simple(background::Context{uint,uint} context)
{
    uint state = context.read()!;
    if (!state) { context.set(1)!; return gpui::TaskPoll.PENDING; }
    context.complete(7)!; return gpui::TaskPoll.READY;
}
fn gpui::TaskPoll? invalid_ready(background::Context{uint,uint} context) { (void)context.read()!; return gpui::TaskPoll.READY; }
fn gpui::TaskPoll? invalid_pending(background::Context{uint,uint} context) { context.complete(1)!; return gpui::TaskPoll.PENDING; }
fn gpui::TaskPoll? invalid_enum(background::Context{uint,uint} context)
{
    gpui::TaskPoll result; *((uint*)&result) = 99; return result;
}
uint main_thread, retained_drops, replaced_drops;
struct Resource { uint id; bool worker_drop; Harness* shared; }
background::Context{Resource,uint} resource_context;
bool check_reentrancy, fail_clone;
excuse { CLONE_FAILURE }
fn void blocked_mutation()
{
    check(@fault_is(resource_context.take_input(), gpui::BORROW_CONFLICT), "Clone/disposal cannot take current future state");
    Resource empty;
    check(@fault_is(resource_context.adopt_input(&empty), gpui::BORROW_CONFLICT), "Clone/disposal cannot replace current future state");
    check(@fault_is(resource_context.complete(1), gpui::BORROW_CONFLICT), "Clone/disposal cannot publish a result reentrantly");
    check(@fault_is(resource_context.sleep_for(1), gpui::BORROW_CONFLICT), "Clone/disposal cannot replace timer state reentrantly");
    check(@fault_is(resource_context.cancel_sleep(), gpui::BORROW_CONFLICT), "Clone/disposal cannot cancel timer state reentrantly");
}
fn Resource? Resource.clone(&self)
{
    blocked_mutation();
    if (fail_clone) return CLONE_FAILURE~;
    return {.id=self.id + 10,.worker_drop=true};
}
fn void Resource.dispose(&self)
{
    if (!self.id) return;
    if (self.worker_drop && check_reentrancy) blocked_mutation();
    if (self.worker_drop) { check(platform::thread_id() != main_thread, "Explicit worker replacement disposes old CPU state on worker"); replaced_drops++; }
    else { check(platform::thread_id() == main_thread, "Retained future resource disposes on app thread"); retained_drops++; }
    *self = {};
}
fn gpui::TaskPoll? replace(background::Context{Resource,uint} context)
{
    resource_context = context; check_reentrancy = true;
    Resource cloned = context.clone_owned()!;
    fail_clone = true;
    check(@fault_is(context.clone_owned(), CLONE_FAILURE), "Failed explicit clone propagates original fault");
    fail_clone = false;
    Resource taken = context.take_input()!;
    context.adopt_input(&taken)!;
    Resource* input = background::access{Resource,uint}(context)!.input;
    check(@fault_is(context.adopt_input(input), gpui::TASK_ALIAS), "Worker replacement rejects its own payload alias");
    Resource value = {.id=2}; context.adopt_input(&value)!;
    check(!value.id, "Explicit future state adoption clears source");
    check_reentrancy = false; cloned.dispose();
    return gpui::TaskPoll.PENDING;
}
fn gpui::TaskPoll? gated_resource(background::Context{Resource,uint} context)
{
    Resource* input = background::access{Resource,uint}(context)!.input;
    input.shared.first.set()!;
    check(input.shared.proceed.wait(5000)!, "Cancelled poll is allowed to return within bound");
    check(context.cancelled()!, "Running future observes cooperative cancellation");
    context.complete(1)!; return gpui::TaskPoll.READY;
}
struct Race { gpui::BackgroundWaker waker; wake::Signal started, closed; uint retired_rejections; }
fn int race_shutdown(void* value)
{
    Race* race = value; race.started.set()!!;
    for (uint i = 0; i < 1000; i++) (void)race.waker.wake()!!;
    check(race.closed.wait(5000)!!, "Shutdown producer observes engine close");
    for (uint i = 0; i < 1000; i++) { if (!race.waker.wake()!!) race.retired_rejections++; }
    return 0;
}
fn gpui::TaskPoll? forever_pending(background::Context{uint,uint} context) { (void)context.read()!; return gpui::TaskPoll.PENDING; }
fn void run()
{
    main_thread = platform::thread_id();
    gpui::BackgroundWaker invalid;
    check(!invalid.wake()!!, "Empty weak waker has no authority");
    invalid = {.directory=gpui::LIMIT + 1,.slot=1,.engine=1,.job=1};
    check(!invalid.wake()!!, "Invalid directory index rejects before lookup");
    gpui::App* app = mem::new(gpui::App); app.init()!!;
    Harness shared; shared.open();
    Task task = background::spawn_future{State,uint}(app, {.shared=&shared}, &poll)!!;
    check(app.wait_background(5000)!!, "Self-woken future finishes without any app flush"); app.flush()!!;
    check(task.take_result()!! == 84 && shared.polls == 3 && shared.active == 0, "Coalesced self wakes produce three nonoverlapping polls");
    gpui::BackgroundWaker old = shared.waker;
    check(!old.wake()!!, "Finished future rejects late wakes"); task.release()!!; shared.close();

    shared.open();
    task = background::spawn_future{State,uint}(app, {.shared=&shared,.gated=true}, &poll)!!;
    check(shared.first.wait(5000)!!, "Suspending future enters its first poll"); dormant(app, task); app.flush()!!;
    (void)app.take_redraw()!!;
    check(!app.needs_work()!! && !app.wait_background(0)!!, "Dormant future creates no app spin or terminal signal");
    check(!old.wake()!!, "Reused job slot rejects former waker generation");
    check(shared.waker.wake()!! && shared.second.wait(5000)!!, "External wake resumes suspended future without app flush");
    Producer first = {.waker=shared.waker}; Producer second = {.waker=shared.waker};
    thread::Thread left; thread::Thread right;
    left.create(&produce, &first)!!; right.create(&produce, &second)!!;
    (void)left.join()!!; (void)right.join()!!;
    check(first.accepted + second.accepted == 200, "Two producer threads can concurrently wake one running future");
    shared.proceed.set()!!; finish(app, task);
    check(task.take_result()!! == 84 && shared.polls == 3 && shared.active == 0, "Concurrent wake wave coalesces to one later poll");
    old = shared.waker; task.release()!!; shared.close();

    task = background::spawn_future{uint,uint}(app, 0, &simple)!!; dormant(app, task);
    gpui::BackgroundJob* job = job_for(task); gpui::BackgroundWaker wake = gpui::background_waker(job);
    gpui::BackgroundEngine* engine = app.background;
    engine.pool.mx.lock()!!; engine.pool.state = thread::ThreadPoolState.STOPPING; engine.pool.mx.unlock();
    check(@fault_is(wake.wake(), thread::POOL_SHUTDOWN), "Failed external reschedule returns pool fault");
    engine.mx.lock()!!; check(!job.queued && !job.done, "Failed external wake preserves retryable dormant state"); engine.mx.unlock();
    engine.pool.mx.lock()!!; engine.pool.state = thread::ThreadPoolState.RUNNING; engine.pool.mx.unlock();
    check(wake.wake()!!, "Dormant wake can retry after failed submission"); finish(app, task);
    check(task.take_result()!! == 7, "Retry delivers the original future result"); task.release()!!;

    shared.open(); task = background::spawn_future{State,uint}(app, {.shared=&shared,.gated=true}, &poll)!!;
    check(shared.first.wait(5000)!!, "Self-reschedule failure future starts"); dormant(app, task);
    check(shared.waker.wake()!! && shared.second.wait(5000)!!, "Failure fixture enters gated poll");
    check(shared.waker.wake()!!, "In-poll wake registered before injected queue fault");
    engine.pool.mx.lock()!!; engine.pool.state = thread::ThreadPoolState.STOPPING; engine.pool.mx.unlock();
    shared.proceed.set()!!; check(app.wait_background(5000)!!, "Self-reschedule fault signals terminal delivery");
    engine.pool.mx.lock()!!; engine.pool.state = thread::ThreadPoolState.RUNNING; engine.pool.mx.unlock();
    app.flush()!!;
    check(task.status()!!.error == thread::POOL_SHUTDOWN && shared.polls == 2, "Failed self-reschedule becomes retained task error");
    task.release()!!; shared.close();

    foreach (background::PollFn{uint,uint} callback : {&invalid_ready, &invalid_pending, &invalid_enum})
    {
        task = background::spawn_future{uint,uint}(app, 0, callback)!!; finish(app, task);
        check(task.status()!!.error == gpui::INVALID_POLL, "Worker Ready/Pending/enum consistency is checked"); task.release()!!;
    }
    task = background::spawn_future{uint,uint}(app, 0, &simple)!!; dormant(app, task);
    job = job_for(task); wake = gpui::background_waker(job);
    engine.mx.lock()!!; job.poll_generation = ulong::max; engine.mx.unlock();
    check(wake.wake()!!, "Generation exhaustion enters checked worker dispatch"); finish(app, task);
    check(task.status()!!.error == gpui::GENERATION_EXHAUSTED, "Poll generation cannot wrap into old context authority"); task.release()!!;

    Resource source = {.id=1,.worker_drop=true};
    task = background::adopt_future{Resource,uint}(app, &source, &replace)!!;
    check(!source.id, "Owned future spawn consumes source explicitly"); dormant(app, task);
    check(replaced_drops == 2 && retained_drops == 0, "Worker replacement/clone and retained cleanup have distinct explicit ownership");
    wake = gpui::background_waker(job_for(task)); task.cancel()!!;
    check(retained_drops == 1 && !wake.wake()!!, "Dormant cancellation disposes retained state once and retires weak wakes");
    task.release()!!; app.flush()!!;

    shared.open(); source = {.id=3,.shared=&shared};
    task = background::adopt_future{Resource,uint}(app, &source, &gated_resource)!!;
    check(shared.first.wait(5000)!!, "Owned future begins running before cancellation");
    task.cancel()!!;
    check(retained_drops == 1, "Cancellation cannot dispose state while its poll is running");
    shared.proceed.set()!!; check(app.wait_background(5000)!!, "Cancelled running future completes its worker entry"); app.flush()!!;
    check(retained_drops == 2 && task.status()!!.phase == gpui::TaskPhase.CANCELLED, "Running cancellation retains task status and disposes state after return");
    task.release()!!; shared.close();

    // Saturate the directory with real engines (their lazy pools have no jobs),
    // then verify constructor rollback without changing caller ownership.
    gpui::App*[63] keep;
    foreach (&entry : keep) { *entry = mem::new(gpui::App); (*entry).init()!!; (void)gpui::background_engine(*entry)!!; }
    gpui::App* rejected = mem::new(gpui::App); rejected.init()!!;
    Resource preserved = {.id=4};
    check(@fault_is(background::adopt_future{Resource,uint}(rejected, &preserved, &replace), gpui::CAPACITY), "Full engine directory rejects admission");
    check(preserved.id == 4 && !rejected.background && !rejected.effect_count && !rejected.tasks.live_leases, "Directory failure preserves source and publishes no engine/task/effect");
    preserved.dispose(); rejected.close()!!; mem::free(rejected);
    foreach (entry : keep) { entry.close()!!; mem::free(entry); }

    // No weak handle contains an App/engine pointer. A producer can safely test
    // retirement even after the app allocation itself has been freed.
    task = background::spawn_future{uint,uint}(app, 0, &forever_pending)!!; dormant(app, task);
    Race race = {.waker=gpui::background_waker(job_for(task)),.started=wake::open()!!,.closed=wake::open()!!};
    thread::Thread racer; racer.create(&race_shutdown, &race)!!;
    check(race.started.wait(5000)!!, "Cross-thread shutdown race starts");
    app.shutdown_background()!!;
    check(task.status()!!.phase == gpui::TaskPhase.CANCELLED, "Shutdown cancels suspended/queued/running future");
    task.release()!!; app.close()!!; mem::free(app);
    race.closed.set()!!; (void)racer.join()!!;
    check(race.retired_rejections == 1000 && !old.wake()!!, "Retired directory rejects wakes after engine and app deallocation");
    race.started.close(); race.closed.close();
    app = mem::new(gpui::App); app.init()!!;
    task = background::spawn_future{uint,uint}(app, 0, &simple)!!; dormant(app, task);
    check(!race.waker.wake()!!, "Reused directory slot cannot revive a former engine");
    task.detach()!!; app.close()!!; mem::free(app);
    gpui::background_directory.mx.lock()!!;
    foreach (entry : gpui::background_directory.entries) check(!entry.engine, "Every engine registration is retired after shutdown");
    gpui::background_directory.mx.unlock();
    io::printn("Background future V89 checks passed: suspension, cross-thread/coalesced wakes, poll scopes, retry/faults, owned state and shutdown retirement");
}
