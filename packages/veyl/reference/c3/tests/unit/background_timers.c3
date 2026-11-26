module background_timer_checks;
import gpui @public, gpui::background @public, gpui::tasks;
import background_future_checks, platform, platform::wake @public, std::thread, std::time::clock, std::io, libc;
import std::collections::deque;
alias Task = tasks::Task{uint};
enum Mode { SLEEP, REPLACE, ZERO, PAST, CANCEL, READY, ORDER, CLOCK_ADMISSION }
struct Shared { wake::Signal armed, proceed; ulong deadline, observed, start; uint polls; bool real; }
struct State { Shared* shared; uint step; Mode mode; }
alias Context = background::Context{State,uint};
ulong tick;
fn ulong fake_clock() => tick; // All reads/writes protected by this engine's mx.
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("BACKGROUND TIMER CHECK FAILED: %s", message); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch err = #expression) return err == expected;
    return false;
}
fn void Shared.open(&self) { *self = {.deadline=200}; self.armed = wake::open()!!; self.proceed = wake::open()!!; }
fn void Shared.close(&self) { self.armed.close(); self.proceed.close(); }
fn gpui::TaskPoll? sleep(Context context)
{
    State state = context.read()!; Shared* shared = state.shared; shared.polls++;
    if (!state.step)
    {
        shared.start = context.now()!;
        if (state.mode == Mode.CLOCK_ADMISSION)
        {
            shared.armed.set()!; check(shared.proceed.wait(5000)!, "Bad-clock admission gate released");
            check(@fault_is(context.sleep_for(10), gpui::INVALID_TIMER_CLOCK), "Backward clock rejects admission");
            check(!context.sleep_status()!.waiting, "Failed clock admission creates no timer");
            context.complete(7)!; return gpui::TaskPoll.READY;
        }
        if (shared.real) { context.sleep_for(25)!; shared.deadline = context.sleep_status()!.deadline; }
        else { context.sleep_until(shared.deadline)!; }
        if (state.mode == Mode.REPLACE)
        {
            context.sleep_for(300)!; check(context.sleep_status()!.deadline == shared.start + 300, "Relative deadline uses background clock");
            context.sleep_until(300)!;
            check(context.cancel_sleep()! && !context.cancel_sleep()!, "Pending sleep cancellation is explicit/idempotent");
            context.sleep_until(shared.deadline)!;
            check(@fault_is(context.sleep_for(ulong::max), gpui::TIMER_OVERFLOW), "Overflow rejects before replacing timer");
            check(context.sleep_status()!.waiting && context.sleep_status()!.deadline == shared.deadline, "Failed delay preserves previous timer");
        }
        if (state.mode == Mode.ZERO) context.sleep_for(0)!;
        if (state.mode == Mode.PAST) context.sleep_until(0)!;
        if (state.mode == Mode.CANCEL) check(context.cancel_sleep()!, "Cancel removes armed sleep");
        state.step = 1; context.set(state)!; shared.armed.set()!;
        if (state.mode == Mode.ORDER)
        {
            check(shared.proceed.wait(5000)!, "Order admission gate released");
            check(@fault_is(context.sleep_for(1), gpui::GENERATION_EXHAUSTED), "Order exhaustion rejects timer replacement");
            check(context.sleep_status()!.waiting && context.sleep_status()!.deadline == shared.deadline, "Failed order admission preserves prior timer");
        }
        if (state.mode == Mode.READY) { context.complete(7)!; return gpui::TaskPoll.READY; }
        return gpui::TaskPoll.PENDING;
    }
    shared.observed = context.now()!;
    if (state.mode != Mode.ZERO && state.mode != Mode.PAST) check(shared.observed >= shared.deadline, "Timer wake never promotes before deadline");
    check(!context.sleep_status()!.waiting, "Fired timer retires before resumed poll");
    context.complete((uint)(shared.observed - shared.start))!; return gpui::TaskPoll.READY;
}
fn void finish(gpui::App* app, Task task)
{
    for (uint i = 0; i < 8 && !task.is_finished()!!; i++)
    {
        check(app.wait_background(5000)!!, "Timer completion wakes app independently"); app.flush()!!;
    }
    check(task.is_finished()!!, "Timer result delivered to foreground task");
}
fn gpui::App* fake_app()
{
    gpui::App* app = mem::new(gpui::App); app.init()!!;
    gpui::BackgroundEngine* engine = gpui::background_engine(app)!!;
    engine.mx.lock()!!; tick = 100; engine.timer_clock = &fake_clock; engine.mx.unlock(); return app;
}
fn void advance(gpui::App* app, ulong value)
{
    gpui::BackgroundEngine* engine = app.background;
    engine.mx.lock()!!; tick = value; engine.timer_changed.signal()!!; engine.mx.unlock();
}
fn void close(gpui::App* app) { app.close()!!; mem::free(app); }
struct Gate { wake::Signal entered, proceed; }
fn void? hold(background::Context{Gate*,uint} context)
{
    Gate* gate = context.read()!; gate.entered.set()!;
    check(gate.proceed.wait(5000)!, "Worker-availability gate released"); context.complete(1)!;
}
uint main_thread, drops;
struct Owned { Shared* shared; uint id; }
fn void Owned.dispose(&self)
{
    if (!self.id) return;
    check(platform::thread_id() == main_thread, "Timed future cleanup runs on app thread"); drops++; *self = {};
}
fn gpui::TaskPoll? gated(background::Context{Owned,uint} context)
{
    Owned* state = background::access{Owned,uint}(context)!.input;
    context.sleep_until(state.shared.deadline)!; state.shared.armed.set()!;
    check(state.shared.proceed.wait(5000)!, "Running timed state may return after timer fault");
    return gpui::TaskPoll.PENDING;
}
fn void run()
{
    main_thread = platform::thread_id();
    gpui::App* app = mem::new(gpui::App); app.init()!!;
    Shared shared; shared.open(); shared.real = true;
    Task task = background::spawn_future{State,uint}(app, {.shared=&shared}, &sleep)!!;
    check(shared.armed.wait(5000)!!, "Real timer arms from worker callback");
    check(app.wait_background(5000)!!, "Real deadline resumes future without app flush"); app.flush()!!;
    check(task.take_result()!! >= 25 && shared.polls == 2, "Monotonic real timer has no early resume");
    task.release()!!; close(app); shared.close();

    app = fake_app(); shared.open();
    task = background::spawn_future{State,uint}(app, {.shared=&shared,.mode=Mode.REPLACE}, &sleep)!!;
    check(shared.armed.wait(5000)!!, "Injected timer arms/replaces atomically"); background_future_checks::dormant(app, task);
    app.flush()!!; (void)app.take_redraw()!!;
    check(!app.needs_work()!! && !app.wait_background(0)!!, "Future deadline creates no app busy loop");
    gpui::BackgroundEngine* engine = app.background;
    engine.mx.lock()!!; tick = 199; gpui::promote_background_timers(engine)!!;
    gpui::BackgroundJob* job = (gpui::BackgroundJob*)gpui::task_slot(task.token, uint)!!.capture;
    check(job.timer_waiting && !job.queued && !job.done, "Before-deadline promotion leaves future dormant"); engine.mx.unlock();
    // A sleeping future must leave both pool workers available for CPU jobs.
    Gate first = {.entered=wake::open()!!,.proceed=wake::open()!!};
    Gate second = {.entered=wake::open()!!,.proceed=wake::open()!!};
    Task left = background::spawn{Gate*,uint}(app, &first, &hold)!!;
    Task right = background::spawn{Gate*,uint}(app, &second, &hold)!!;
    check(first.entered.wait(5000)!! && second.entered.wait(5000)!!, "Sleeping timer occupies neither pool worker");
    first.proceed.set()!!; second.proceed.set()!!; finish(app, left); finish(app, right);
    left.release()!!; right.release()!!;
    first.entered.close(); first.proceed.close(); second.entered.close(); second.proceed.close();
    advance(app, 200); finish(app, task);
    check(task.take_result()!! == 100 && shared.polls == 2, "Exact deadline resumes once after replacement"); task.release()!!;
    shared.close(); close(app);

    app = fake_app();
    Shared[3] batch; Task[3] timed;
    foreach (i, &item : batch)
    {
        item.open(); item.deadline = i == 0 ? 200 : 150;
        timed[i] = background::spawn_future{State,uint}(app, {.shared=item}, &sleep)!!;
        check(item.armed.wait(5000)!!, "Ordered deadline batch arms"); background_future_checks::dormant(app, timed[i]);
    }
    first = {.entered=wake::open()!!,.proceed=wake::open()!!}; second = {.entered=wake::open()!!,.proceed=wake::open()!!};
    left = background::spawn{Gate*,uint}(app, &first, &hold)!!; right = background::spawn{Gate*,uint}(app, &second, &hold)!!;
    check(first.entered.wait(5000)!! && second.entered.wait(5000)!!, "Both workers held for enqueue-order observation");
    engine = app.background; engine.mx.lock()!!; tick = 200; gpui::promote_background_timers(engine)!!; engine.mx.unlock();
    engine.mx.lock()!!;
    gpui::BackgroundLane* lane = &engine.ready.lanes[(uint)gpui::BackgroundPriority.MEDIUM];
    check(engine.ready.count == 3 && lane.count == 3 &&
        lane.entries[lane.start].slot == gpui::task_index(timed[1].token) &&
        lane.entries[(lane.start + 1) % gpui::LIMIT].slot == gpui::task_index(timed[2].token) &&
        lane.entries[(lane.start + 2) % gpui::LIMIT].slot == gpui::task_index(timed[0].token),
        "Due timers enqueue by deadline then registration, independently of parallel execution order");
    engine.mx.unlock(); first.proceed.set()!!; second.proceed.set()!!;
    foreach (&entry : timed) { finish(app, *entry); check(entry.take_result()!! == 100, "Every due timer delivers its result"); entry.release()!!; }
    finish(app, left); finish(app, right); left.release()!!; right.release()!!;
    foreach (&item : batch) item.close();
    first.entered.close(); first.proceed.close(); second.entered.close(); second.proceed.close(); close(app);

    // A timer failure on a job already queued by another wake cannot reclaim
    // its payload; the queued worker entry must consume the retained fault.
    app = fake_app(); shared.open(); task = background::spawn_future{State,uint}(app, {.shared=&shared}, &sleep)!!;
    check(shared.armed.wait(5000)!!, "Queued timer fault fixture arms"); background_future_checks::dormant(app, task);
    first = {.entered=wake::open()!!,.proceed=wake::open()!!}; second = {.entered=wake::open()!!,.proceed=wake::open()!!};
    left = background::spawn{Gate*,uint}(app, &first, &hold)!!; right = background::spawn{Gate*,uint}(app, &second, &hold)!!;
    check(first.entered.wait(5000)!! && second.entered.wait(5000)!!, "Workers held while future queues");
    engine = app.background; job = (gpui::BackgroundJob*)gpui::task_slot(task.token, uint)!!.capture;
    gpui::BackgroundWaker wake = gpui::background_waker(job); check(wake.wake()!!, "External wake queues timer-bearing job");
    engine.mx.lock()!!; gpui::background_timer_fail(job, gpui::INVALID_TIMER_CLOCK);
    check(job.queued && !job.done && job.timer_error == gpui::INVALID_TIMER_CLOCK, "Queued timer fault retains job until dispatch"); engine.mx.unlock();
    first.proceed.set()!!; second.proceed.set()!!; finish(app, task);
    check(task.status()!!.error == gpui::INVALID_TIMER_CLOCK && shared.polls == 1, "Queued fault skips user repoll and becomes task failure");
    task.release()!!; finish(app, left); finish(app, right); left.release()!!; right.release()!!;
    first.entered.close(); first.proceed.close(); second.entered.close(); second.proceed.close(); shared.close(); close(app);

    foreach (Mode mode : {Mode.ZERO, Mode.PAST, Mode.READY})
    {
        app = fake_app(); shared.open();
        task = background::spawn_future{State,uint}(app, {.shared=&shared,.mode=mode}, &sleep)!!; finish(app, task);
        check(task.status()!!.phase == gpui::TaskPhase.READY, "Zero/past/ready timer cases complete");
        task.release()!!;
        engine = app.background; engine.mx.lock()!!;
        foreach (entry : engine.jobs) check(!entry, "Completion retires timer before job reclamation"); engine.mx.unlock();
        close(app); shared.close();
    }
    app = fake_app(); shared.open();
    task = background::spawn_future{State,uint}(app, {.shared=&shared,.mode=Mode.CANCEL}, &sleep)!!;
    check(shared.armed.wait(5000)!!, "Cancelled timer fixture starts"); background_future_checks::dormant(app, task);
    advance(app, 1000); app.flush()!!;
    check(!task.is_finished()!! && shared.polls == 1, "Cancelled timer cannot wake its dormant job");
    task.release()!!; close(app); shared.close();

    app = fake_app(); shared.open();
    task = background::spawn_future{State,uint}(app, {.shared=&shared,.mode=Mode.ORDER}, &sleep)!!;
    check(shared.armed.wait(5000)!!, "Order exhaustion fixture arms prior timer"); engine = app.background;
    engine.mx.lock()!!; engine.timer_order = ulong::max; engine.mx.unlock(); shared.proceed.set()!!;
    background_future_checks::dormant(app, task); advance(app, 200); finish(app, task);
    check(task.take_result()!! == 100, "Original timer survives failed order replacement"); task.release()!!; close(app); shared.close();

    app = fake_app(); shared.open();
    task = background::spawn_future{State,uint}(app, {.shared=&shared,.mode=Mode.CLOCK_ADMISSION}, &sleep)!!;
    check(shared.armed.wait(5000)!!, "Backward admission fixture reads original time"); advance(app, 99); shared.proceed.set()!!; finish(app, task);
    check(task.take_result()!! == 7 && !app.background.timer_started, "Bad clock admission preserves timer/thread absence"); task.release()!!; close(app); shared.close();

    // Due submission fault is a job failure; it does not strand ownership.
    app = fake_app(); shared.open(); task = background::spawn_future{State,uint}(app, {.shared=&shared}, &sleep)!!;
    check(shared.armed.wait(5000)!!, "Pool fault fixture arms"); background_future_checks::dormant(app, task); engine = app.background;
    engine.pool.mx.lock()!!; engine.pool.state = thread::ThreadPoolState.STOPPING; engine.pool.mx.unlock();
    advance(app, 200); check(app.wait_background(5000)!!, "Due pool failure signals app");
    engine.pool.mx.lock()!!; engine.pool.state = thread::ThreadPoolState.RUNNING; engine.pool.mx.unlock();
    app.flush()!!; check(task.status()!!.error == thread::POOL_SHUTDOWN, "Due pool failure retained on task"); task.release()!!; close(app); shared.close();

    app = fake_app(); shared.open(); task = background::spawn_future{State,uint}(app, {.shared=&shared}, &sleep)!!;
    check(shared.armed.wait(5000)!!, "Clock-fault timer arms"); background_future_checks::dormant(app, task);
    advance(app, 99); finish(app, task);
    check(task.status()!!.error == gpui::INVALID_TIMER_CLOCK, "Dispatcher clock failure wakes failed future"); task.release()!!; close(app); shared.close();

    app = fake_app(); shared.open(); Owned source = {.shared=&shared,.id=1};
    task = background::adopt_future{Owned,uint}(app, &source, &gated)!!;
    check(shared.armed.wait(5000)!!, "Owned running timer fixture arms"); engine = app.background;
    engine.mx.lock()!!; gpui::fail_background_timers(engine, gpui::INVALID_TIMER_CLOCK); engine.mx.unlock();
    check(!drops && !app.wait_background(0)!!, "Timer fault preserves running input until poll return");
    shared.proceed.set()!!; finish(app, task);
    check(drops == 1 && task.status()!!.error == gpui::INVALID_TIMER_CLOCK, "Running timer fault cleans retained input on main"); task.release()!!; close(app); shared.close();

    // Far-future waits must be interrupted by shutdown, never joined by waiting
    // for the deadline. Owned state and stale wakes retire through normal close.
    app = fake_app(); shared.open(); shared.deadline = ulong::max;
    task = background::spawn_future{State,uint}(app, {.shared=&shared}, &sleep)!!;
    check(shared.armed.wait(5000)!!, "Far-future shutdown timer arms"); background_future_checks::dormant(app, task);
    task.detach()!!; close(app); shared.close();
    io::printn("Background timer V91 checks passed: real/injected deadlines, no early wake, free workers, replacement/cancel, failures and joined shutdown");
}
