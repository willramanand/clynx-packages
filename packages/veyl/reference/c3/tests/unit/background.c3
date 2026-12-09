module background_checks;
import gpui @public, gpui::background @public, gpui::tasks, gpui::future;
import ownership, platform, platform::wake @public, std::thread, std::atomic, std::io, libc;
struct Gate { wake::Signal entered, proceed; }
struct Input { uint value; Gate* gate; gpui::App* probe; }
alias Context = background::Context{Input, uint};
alias Task = tasks::Task{uint};
Context escaped;
uint worker_thread;
excuse { EXPECTED_FAILURE }
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("BACKGROUND CHECK FAILED: %s", message); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch err = #expression) return err == expected;
    return false;
}
fn void Gate.open(&self) { self.entered = wake::open()!!; self.proceed = wake::open()!!; }
fn void Gate.close(&self) { self.entered.close(); self.proceed.close(); }
fn void? compute(Context context)
{
    Input input = context.read()!;
    if (escaped.token.generation)
    {
        if (catch err = escaped.read()) { check(err == gpui::STALE_BACKGROUND || err == gpui::WRONG_THREAD, "Old worker context rejects before dereferencing retired storage"); }
        else { check(false, "Previous callback context must expire"); }
    }
    escaped = context; worker_thread = platform::thread_id();
    if (input.probe) check(@fault_is(input.probe.now(), gpui::WRONG_THREAD), "Worker cannot access app context");
    if (input.gate)
    {
        input.gate.entered.set()!;
        check(input.gate.proceed.wait(5000)!, "Worker gate is released within bound");
    }
    context.complete(input.value * 2)!;
    check(@fault_is(context.complete(99), gpui::RESULT_ALREADY_SET), "Worker cannot overwrite transferred output");
}
fn void finish(gpui::App* app, Task task)
{
    for (uint i = 0; i < 8 && !task.is_finished()!!; i++)
    {
        check(app.wait_background(5000)!!, "Real completion signals bounded wait"); app.flush()!!;
    }
    check(task.is_finished()!!, "Completion reaches foreground task");
}
uint input_drops, output_drops;
uint main_thread;
struct OwnedInput { uint value; Gate* gate; bool cooperative; }
fn void OwnedInput.dispose(&self)
{
    if (!self.value) return;
    check(platform::thread_id() == main_thread, "Input disposal stays on app thread"); input_drops++; *self = {};
}
struct OwnedResult { uint value; }
fn void OwnedResult.dispose(&self)
{
    if (!self.value) return;
    check(platform::thread_id() == main_thread, "Output disposal stays on app thread"); output_drops++; *self = {};
}
alias OwnedContext = background::Context{OwnedInput, OwnedResult};
alias OwnedTask = tasks::Task{OwnedResult};
fn void? own(OwnedContext context)
{
    // Trusted typed adapter accesses checked payload; generic copying rejects
    // declared disposable inputs. Only the worker reads these transferred fields.
    OwnedInput* input = background::access{OwnedInput, OwnedResult}(context)!.input;
    if (input.gate) input.gate.entered.set()!;
    if (input.cooperative)
    {
        while (!context.cancelled()!) thread::yield();
        return;
    }
    if (input.gate) check(input.gate.proceed.wait(5000)!, "Owned worker release bounded");
    OwnedResult result = {input.value + 1}; context.complete_adopt(&result)!;
    check(!result.value, "Worker result adoption empties source");
}
fn void? output_then_error(OwnedContext context)
{
    OwnedResult value = {33}; context.complete_adopt(&value)!; return EXPECTED_FAILURE~;
}
fn void? no_result(Context context) { (void)context.read()!; }
uint queued_calls;
fn void? queued(OwnedContext context)
{
    (void)atomic::fetch_add(&queued_calls, (uint)1);
    OwnedResult result = {55}; context.complete_adopt(&result)!;
}
uint foreground_polls;
fn gpui::TaskPoll? sleeping(future::Context{uint,uint} context)
{
    (void)context.read()!; foreground_polls++; return gpui::TaskPoll.PENDING;
}
struct AwaitState { Task source; } // Borrowed alias; run() retains source lease.
fn gpui::TaskPoll? await_result(future::Context{AwaitState,uint} context)
{
    Task source = context.read()!.source;
    if (!source.is_finished()!)
    {
        (void)source.register_waker(context.waker()!)!; return gpui::TaskPoll.PENDING;
    }
    context.complete(source.read_result()! + 1)!; return gpui::TaskPoll.READY;
}
fn void run()
{
    main_thread = platform::thread_id();
    gpui::App* app = mem::new(gpui::App); defer mem::free(app); app.init()!!;
    Gate gate; gate.open();
    Task task = background::spawn{Input,uint}(app, {.value=21,.gate=&gate,.probe=app}, &compute)!!;
    check(gate.entered.wait(5000)!!, "Pool starts a real worker");
    check(worker_thread != main_thread, "Worker differs from owning app thread");
    check(@fault_is(escaped.read(), gpui::WRONG_THREAD), "Worker context rejects app thread");
    app.flush()!!;
    check(!task.is_finished()!! && !app.wait_background(0)!!, "Pending job does not manufacture completions");
    (void)app.take_redraw()!!; check(!app.needs_work()!!, "Running CPU job alone does not keep app loop busy");
    gate.proceed.set()!!;
    check(app.wait_background(5000)!! && app.wait_background(0)!!, "Manual signal retains completion before delivery");
    check(app.needs_work()!!, "Completed CPU job makes app report ready work");
    app.flush()!!;
    check(task.take_result()!! == 42 && !app.wait_background(0)!!, "Pump delivers result and resets signal");
    task.release()!!; gate.close();
    // Shutdown/restart also changes engine identity; old TLS token cannot alias.
    app.shutdown_background()!!;
    task = background::spawn{Input,uint}(app, {.value=9}, &compute)!!; finish(app, task);
    check(task.take_result()!! == 18, "Restarted engine computes new result"); task.release()!!;
    task = background::spawn{Input,uint}(app, {}, &no_result)!!; finish(app, task);
    check(task.status()!!.error == gpui::BACKGROUND_NO_RESULT, "Missing worker output becomes task failure"); task.release()!!;
    app.shutdown_background()!!;

    gate.open();
    task = background::spawn{Input,uint}(app, {.value=12,.gate=&gate}, &compute)!!;
    Task dependent = future::spawn{AwaitState,uint}(app, {task}, &await_result)!!;
    check(gate.entered.wait(5000)!!, "Dependency worker starts"); app.flush()!!;
    check(!dependent.is_finished()!!, "Foreground dependency suspends until worker completion");
    gate.proceed.set()!!; finish(app, task); app.flush()!!;
    check(dependent.take_result()!! == 25, "Worker result wakes dependent foreground task through FIFO");
    app.shutdown_background()!!;
    check(task.read_result()!! == 24, "Ready result remains available after engine shutdown");
    task.release()!!; dependent.release()!!; gate.close();

    input_drops = 0; output_drops = 0;
    OwnedInput source = {.value=40};
    OwnedTask owned = background::adopt{OwnedInput,OwnedResult}(app, &source, &own)!!;
    check(!source.value, "Admission explicitly consumes owned input");
    check(app.wait_background(5000)!!, "Owned completion signaled"); app.flush()!!;
    check(input_drops == 1 && output_drops == 0, "Input disposed on delivery, result retained by task");
    OwnedResult result = owned.take_result()!!;
    check(result.value == 41, "Owned result transfers from worker through task");
    owned.release()!!; result.dispose();
    check(output_drops == 1, "Taken result disposed once by caller");

    // Failure after output publication cleans both transferred values on main.
    source = {.value=22}; owned = background::adopt{OwnedInput,OwnedResult}(app, &source, &output_then_error)!!;
    check(app.wait_background(5000)!!, "Faulted completion signaled"); app.flush()!!;
    check(owned.status()!!.error == EXPECTED_FAILURE && input_drops == 2 && output_drops == 2, "Worker fault keeps task error and cleans staged output");
    owned.release()!!;

    // Cancel, drain task marker, and reuse its slot while the old worker is live.
    gate.open(); source = {.value=70,.gate=&gate};
    owned = background::adopt{OwnedInput,OwnedResult}(app, &source, &own)!!;
    check(gate.entered.wait(5000)!!, "Owned worker entered before cancel");
    owned.cancel()!!; owned.release()!!; app.flush()!!;
    check(input_drops == 2 && output_drops == 2, "Cancellation preserves running job storage");
    foreground_polls = 0;
    task = future::spawn{uint,uint}(app, 1, &sleeping)!!; app.flush()!!;
    check(foreground_polls == 1, "Replacement task initially polls once");
    gate.proceed.set()!!; check(app.wait_background(5000)!!, "Cancelled worker can finish safely"); app.flush()!!;
    check(input_drops == 3 && output_drops == 3 && foreground_polls == 1, "Late old completion cleans resources without waking reused task");
    task.release()!!; app.flush()!!; gate.close(); app.shutdown_background()!!;

    // Two cooperative running jobs occupy the pool; queued callbacks must be
    // cancelled rather than run during shutdown. Joining is itself the fence.
    Gate second; gate.open(); second.open();
    source = {.value=80,.gate=&gate,.cooperative=true};
    OwnedTask first = background::adopt{OwnedInput,OwnedResult}(app, &source, &own)!!;
    check(gate.entered.wait(5000)!!, "First shutdown worker entered");
    source = {.value=81,.gate=&second,.cooperative=true};
    OwnedTask other = background::adopt{OwnedInput,OwnedResult}(app, &source, &own)!!;
    check(second.entered.wait(5000)!!, "Second shutdown worker entered");
    queued_calls = 0;
    OwnedTask[62] waiting;
    foreach (i, &entry : waiting)
    {
        source = {.value=(uint)i + 100}; *entry = background::adopt{OwnedInput,OwnedResult}(app, &source, &queued)!!;
    }
    source = {.value=500};
    check(@fault_is(background::adopt{OwnedInput,OwnedResult}(app, &source, &queued), gpui::CAPACITY) && source.value == 500, "Capacity failure preserves caller ownership");
    check(@fault_is(app.close(), ownership::OWNERS_REMAIN), "Close rejects live task owners before stopping engine");
    app.shutdown_background()!!;
    check(!app.background && queued_calls == 0, "Shutdown joins all workers and skips cancelled queue");
    check(input_drops == 67 && output_drops == 3, "Shutdown disposes all 64 remaining inputs on main");
    check(first.status()!!.phase == gpui::TaskPhase.CANCELLED && other.status()!!.phase == gpui::TaskPhase.CANCELLED, "Joined task cancellation remains observable");
    first.release()!!; other.release()!!;
    foreach (&entry : waiting) entry.release()!!;
    app.flush()!!; gate.close(); second.close();

    // Exercise pool rejection after staging without changing caller data or
    // publishing a task. Test-only state injection uses the pool's own lock.
    gpui::BackgroundEngine* engine = gpui::background_engine(app)!!;
    engine.pool.mx.lock()!!; engine.pool.state = thread::ThreadPoolState.STOPPING; engine.pool.mx.unlock();
    uint effects = app.effect_count;
    check(@fault_is(background::adopt{OwnedInput,OwnedResult}(app, &source, &queued), thread::POOL_SHUTDOWN), "Rejected pool submission returns original fault");
    check(source.value == 500 && app.effect_count == effects && app.tasks.live_leases == 0, "Failed submission preserves input and task/effect admission");
    foreach (job : engine.jobs) check(!job, "Failed admission publishes no job record");
    engine.pool.mx.lock()!!; engine.pool.state = thread::ThreadPoolState.RUNNING; engine.pool.mx.unlock();
    // Exercise completion/collection while both workers move through a full
    // batch, rather than only cancelling the capacity-filling queue.
    queued_calls = 0; OwnedTask[64] wave;
    foreach (i, &entry : wave)
    {
        OwnedInput value = {.value=(uint)i + 1};
        *entry = background::adopt{OwnedInput,OwnedResult}(app, &value, &queued)!!;
    }
    for (uint round = 0; round < 256; round++)
    {
        app.flush()!!; bool pending = false;
        foreach (entry : wave) { if (!entry.is_finished()!!) pending = true; }
        if (!pending) break;
        check(app.wait_background(5000)!!, "Full result wave continues through completion signals");
    }
    foreach (&entry : wave)
    {
        OwnedResult value = entry.take_result()!!;
        check(value.value == 55, "Every concurrent result has its own retained value");
        value.dispose(); entry.release()!!;
    }
    check(queued_calls == 64 && input_drops == 131 && output_drops == 67, "Full completion wave disposes all payloads once");
    source.dispose(); check(input_drops == 132, "Rejected source remains caller-owned for explicit disposal");
    app.close()!!;
    // App close also joins detached cooperative work when no external task
    // leases remain, rather than freeing the engine beneath its callback.
    *app = {}; app.init()!!;
    gate.open(); source = {.value=700,.gate=&gate,.cooperative=true};
    owned = background::adopt{OwnedInput,OwnedResult}(app, &source, &own)!!;
    check(gate.entered.wait(5000)!!, "Detached close worker entered"); owned.detach()!!;
    app.close()!!; gate.close();
    check(input_drops == 133, "App close joins detached worker and disposes its input");
    io::printn("Background V88 checks passed: real workers, owned handoff, event wake, cancellation/reuse, bounded admission and joined shutdown");
}
