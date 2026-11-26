module background_priority_checks;
import gpui @public, gpui::background @public, gpui::tasks;
import background_future_checks, background_timer_checks, platform, platform::wake @public, std::thread, std::atomic, std::io, libc;
alias Priority = gpui::BackgroundPriority;
alias Task = tasks::Task{uint};
struct Trace { thread::Mutex mx; uint[20] ids; uint count; }
struct Job { wake::Signal entered, proceed; uint id; Priority priority; Trace* trace; }
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("BACKGROUND PRIORITY CHECK FAILED: %s", message); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch err = #expression) return err == expected;
    return false;
}
fn void Job.open(&self, uint id = 0, Priority priority = Priority.MEDIUM, Trace* trace = null)
{
    *self = {.entered=wake::open()!!,.proceed=wake::open()!!,.id=id,.priority=priority,.trace=trace};
}
fn void Job.close(&self) { self.entered.close(); self.proceed.close(); }
fn void Trace.append(&self, uint id)
{
    self.mx.lock()!!; defer self.mx.unlock(); check(self.count < 20, "Trace capacity"); self.ids[self.count++] = id;
}
fn void? execute(background::Context{Job*,uint} context)
{
    Job* job = context.read()!;
    check(context.priority()! == job.priority, "Initial CPU callback retains explicit/default priority");
    if (job.trace) job.trace.append(job.id);
    job.entered.set()!; check(job.proceed.wait(5000)!, "Selected callback released within bound");
    context.complete(job.id)!;
}
fn void finish(gpui::App* app, Task task) { background_future_checks::finish(app, task); }
fn gpui::BackgroundJob* job_for(Task task) => gpui::task_slot(task.token, uint)!!.capture;
uint main_thread, drops, calls;
struct Owned { uint id; }
fn void Owned.dispose(&self)
{
    if (!self.id) return;
    check(platform::thread_id() == main_thread, "Cancelled priority input disposes on app thread"); drops++; *self = {};
}
fn void? should_skip(background::Context{Owned,uint} context)
{
    (void)atomic::fetch_add(&calls, (uint)1); context.complete(1)!;
}
struct FutureControl { wake::Signal waiting; gpui::BackgroundWaker waker; Trace* trace; uint polls; }
struct FutureState { FutureControl* control; uint step; }
fn gpui::TaskPoll? future(background::Context{FutureState,uint} context)
{
    FutureState state = context.read()!; state.control.polls++;
    check(context.priority()! == Priority.HIGH, "Initial/self/external/timer poll retains future priority");
    if (!state.step)
    {
        state.step = 1; context.set(state)!;
        gpui::BackgroundWaker wake = context.waker()!; (void)wake.wake()!; return gpui::TaskPoll.PENDING;
    }
    if (state.step == 1)
    {
        state.step = 2; context.set(state)!; context.sleep_until(200)!;
        state.control.waker = context.waker()!; state.control.waiting.set()!; return gpui::TaskPoll.PENDING;
    }
    check(context.now()! >= 200 && !context.sleep_status()!.waiting, "Timer wake retains its readiness semantics");
    state.control.trace.append(77); context.complete(77)!; return gpui::TaskPoll.READY;
}
fn void run()
{
    main_thread = platform::thread_id();
    gpui::App* app = mem::new(gpui::App); app.init()!!;
    Trace trace; trace.mx.init()!!;
    Job first; Job second; first.open(); second.open();
    Task left = background::spawn{Job*,uint}(app, &first, &execute)!!;
    Task right = background::spawn{Job*,uint}(app, &second, &execute)!!;
    check(first.entered.wait(5000)!! && second.entered.wait(5000)!!, "Both workers occupied before priority batch admission");
    gpui::BackgroundEngine* engine = app.background;
    engine.mx.lock()!!; engine.ready.cursor = 0; engine.mx.unlock();
    Job[20] jobs; Task[20] tasks;
    // Arrival order deliberately puts all low/medium jobs before high jobs.
    foreach (i, &job : jobs)
    {
        Priority priority = i < 2 ? Priority.LOW : i < 8 ? Priority.MEDIUM : Priority.HIGH;
        job.open((uint)i, priority, &trace);
        tasks[i] = background::spawn{Job*,uint}(app, job, &execute, priority)!!;
    }
    // Invalid identity/counters must reject before changing the queue or reading
    // an invalid job pointer. Workers remain gated while this test restores it.
    engine.mx.lock()!!;
    gpui::BackgroundLane* lane = &engine.ready.lanes[(uint)Priority.HIGH];
    gpui::BackgroundReady saved = lane.entries[lane.start]; uint count = engine.ready.count;
    lane.entries[lane.start].generation++;
    check(@fault_is(gpui::claim_background_ready(engine), gpui::INVALID_BACKGROUND_QUEUE) && engine.ready.count == count,
        "Stale queue generation rejects atomically before claim");
    lane.entries[lane.start] = saved; lane.entries[lane.start].slot = gpui::LIMIT;
    check(@fault_is(gpui::claim_background_ready(engine), gpui::INVALID_BACKGROUND_QUEUE), "Out-of-range ready slot rejects before access");
    lane.entries[lane.start] = saved; engine.ready.cursor = 10;
    check(@fault_is(gpui::choose_background_ready(&engine.ready), gpui::INVALID_BACKGROUND_QUEUE), "Malformed weighted cursor rejects");
    engine.ready.cursor = 0; engine.ready.count = gpui::LIMIT + 1;
    check(@fault_is(gpui::choose_background_ready(&engine.ready), gpui::INVALID_BACKGROUND_QUEUE), "Malformed total ready count rejects");
    engine.ready.count = count; engine.mx.unlock();
    const uint[20] EXPECTED = {8,2,9,0,10,3,11,12,4,13,14,5,15,1,16,6,17,18,7,19};
    first.proceed.set()!!;
    foreach (turn, id : EXPECTED)
    {
        check(jobs[id].entered.wait(5000)!!, "Live selection follows 6:3:1 opportunities with FIFO within each lane");
        trace.mx.lock()!!; check(trace.count == turn + 1 && trace.ids[turn] == id, "Actual callback order matches weighted schedule"); trace.mx.unlock();
        jobs[id].proceed.set()!!;
    }
    second.proceed.set()!!;
    foreach (i, &task : tasks) { finish(app, *task); check(task.take_result()!! == i, "Every weighted job retains its own result"); task.release()!!; jobs[i].close(); }
    finish(app, left); finish(app, right); left.release()!!; right.release()!!; first.close(); second.close();

    // Invalid priority must fail before clearing an explicitly owned source.
    Owned source = {.id=10}; Priority invalid; *((uint*)&invalid) = 99;
    uint effects = app.effect_count;
    check(@fault_is(background::adopt{Owned,uint}(app, &source, &should_skip, invalid), gpui::INVALID_BACKGROUND_PRIORITY), "Invalid priority rejected by ordinary runtime check");
    check(source.id == 10 && app.effect_count == effects, "Invalid priority preserves caller ownership and effects"); source.dispose();
    source = {.id=12}; effects = app.effect_count;
    engine.pool.mx.lock()!!; engine.pool.state = thread::ThreadPoolState.STOPPING; engine.pool.mx.unlock();
    check(@fault_is(background::adopt{Owned,uint}(app, &source, &should_skip, Priority.LOW), thread::POOL_SHUTDOWN), "Rejected ready submission propagates pool fault after preparation");
    check(source.id == 12 && drops == 1 && app.effect_count == effects && !engine.ready.count, "Staged priority admission failure preserves source, cleanup and ready/effect queues");
    engine.pool.mx.lock()!!; engine.pool.state = thread::ThreadPoolState.RUNNING; engine.pool.mx.unlock(); source.dispose();

    first.open(); second.open();
    left = background::spawn{Job*,uint}(app, &first, &execute)!!; right = background::spawn{Job*,uint}(app, &second, &execute)!!;
    check(first.entered.wait(5000)!! && second.entered.wait(5000)!!, "Workers gated for cancelled-priority cleanup");
    engine.mx.lock()!!; engine.ready.cursor = 0; engine.mx.unlock();
    source = {.id=11}; Task cancelled = background::adopt{Owned,uint}(app, &source, &should_skip, Priority.HIGH)!!;
    cancelled.cancel()!!; check(drops == 2 && !source.id, "Queued cancellation retains transferred input until claim");
    Job next; next.open(); Task follower = background::spawn{Job*,uint}(app, &next, &execute)!!;
    first.proceed.set()!!; check(next.entered.wait(5000)!!, "Cancelled high-priority marker is consumed without calling user code"); app.flush()!!;
    check(drops == 3 && calls == 0 && cancelled.status()!!.phase == gpui::TaskPhase.CANCELLED, "Cancelled marker cleans input once on app thread");
    next.proceed.set()!!; second.proceed.set()!!;
    finish(app, follower); finish(app, left); finish(app, right);
    follower.release()!!; left.release()!!; right.release()!!; cancelled.release()!!; next.close(); first.close(); second.close();
    app.close()!!; mem::free(app);

    app = background_timer_checks::fake_app(); engine = app.background;
    trace.count = 0; FutureControl control = {.waiting=wake::open()!!,.trace=&trace};
    Task timed = background::spawn_future{FutureState,uint}(app, {.control=&control}, &future, Priority.HIGH)!!;
    check(control.waiting.wait(5000)!!, "High-priority future self-resumes then sleeps"); background_future_checks::dormant(app, timed);
    first.open(); second.open();
    left = background::spawn{Job*,uint}(app, &first, &execute)!!; right = background::spawn{Job*,uint}(app, &second, &execute)!!;
    check(first.entered.wait(5000)!! && second.entered.wait(5000)!!, "Workers gated before priority wake competition");
    engine.mx.lock()!!; engine.ready.cursor = 0; engine.mx.unlock();
    Job low; low.open(99, Priority.LOW, &trace); Task lower = background::spawn{Job*,uint}(app, &low, &execute, Priority.LOW)!!;
    check(control.waker.wake()!!, "External future wake queues at inherited priority");
    background_timer_checks::advance(app, 200);
    engine.mx.lock()!!; gpui::promote_background_timers(engine)!!; engine.mx.unlock();
    first.proceed.set()!!; check(low.entered.wait(5000)!!, "Lower-priority callback follows ready high future");
    trace.mx.lock()!!; check(trace.count == 2 && trace.ids[0] == 77 && trace.ids[1] == 99, "Self/external/timer scheduling retains high lane"); trace.mx.unlock();
    low.proceed.set()!!; second.proceed.set()!!;
    finish(app, timed); finish(app, lower); finish(app, left); finish(app, right);
    check(timed.take_result()!! == 77 && control.polls == 3, "Future priority survives all three poll sources");
    timed.release()!!; lower.release()!!; left.release()!!; right.release()!!;
    low.close(); first.close(); second.close(); control.waiting.close(); app.close()!!; mem::free(app); trace.mx.destroy();
    io::printn("Background priority V93 checks passed: weighted live dispatch, FIFO/low progress, inherited wakes/timers, invalid queue/priority checks and cancellation");
}
