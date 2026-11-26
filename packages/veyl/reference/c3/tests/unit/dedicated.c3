module dedicated_checks;
import gpui @public, gpui::background @public, gpui::tasks;
import background_future_checks, background_timer_checks, ownership, platform, platform::wake @public;
import std::thread, std::atomic, std::io, libc;
alias Task = tasks::Task{uint};
tlocal uint counter;
uint main_thread, drops, queued_calls;
struct Gate { wake::Signal entered, proceed; }
struct Input { uint delta; Gate* gate; gpui::Dedicated probe; }
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("DEDICATED CHECK FAILED: %s", message); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch err = #expression) return err == expected;
    return false;
}
fn void Gate.open(&self) { self.entered = wake::open()!!; self.proceed = wake::open()!!; }
fn void Gate.close(&self) { self.entered.close(); self.proceed.close(); }
fn void? add(background::Context{Input,uint} context)
{
    Input input = context.read()!;
    check(context.dedicated()! && context.priority()! == gpui::BackgroundPriority.MEDIUM, "Session callbacks have dedicated routing and FIFO priority");
    check(platform::thread_id() != main_thread, "Dedicated callback uses a real worker thread");
    if (input.probe.app) check(@fault_is(input.probe.status(), gpui::WRONG_THREAD), "Dedicated handle remains main-thread owned");
    @pool() { uint[] scratch = mem::temp_array(uint, 4); scratch[0] = input.delta; counter += scratch[0]; };
    if (input.gate)
    {
        input.gate.entered.set()!; check(input.gate.proceed.wait(5000)!, "Dedicated callback gate released");
    }
    context.complete(counter)!;
}
fn void finish(gpui::App* app, Task task) { background_future_checks::finish(app, task); }
struct FutureState { Control* control; uint step; }
alias Context = background::Context{FutureState,uint};
struct Control { wake::Signal waiting; gpui::BackgroundWaker waker; uint thread, polls; Context previous; }
fn gpui::TaskPoll? future(Context context)
{
    FutureState state = context.read()!; Control* control = state.control;
    check(context.dedicated()!, "Future wake stays on session routing");
    if (!control.thread) control.thread = platform::thread_id();
    check(control.thread == platform::thread_id(), "Every poll uses the same dedicated native thread");
    if (control.previous.token.poll) check(@fault_is(control.previous.read(), gpui::STALE_BACKGROUND), "Prior poll expires on the same dedicated thread");
    control.previous = context; control.polls++; counter++;
    if (!state.step)
    {
        state.step = 1; context.set(state)!;
        gpui::BackgroundWaker waker = context.waker()!; (void)waker.wake()!; return gpui::TaskPoll.PENDING;
    }
    if (state.step == 1)
    {
        state.step = 2; context.set(state)!; context.sleep_until(200)!;
        control.waker = context.waker()!; control.waiting.set()!; return gpui::TaskPoll.PENDING;
    }
    check(context.now()! >= 200 && counter == 3, "Timer resumes thread-local future state on its session");
    context.complete(control.thread)!; return gpui::TaskPoll.READY;
}
fn int wake_foreign(void* value)
{
    gpui::BackgroundWaker* waker = value;
    for (uint i = 0; i < 16; i++) (void)waker.wake()!!;
    return 0;
}
struct Owned { uint id; Gate* gate; }
fn void Owned.dispose(&self)
{
    if (!self.id) return;
    check(platform::thread_id() == main_thread, "Retained session input disposes on app thread"); drops++; *self = {};
}
fn void? cooperate(background::Context{Owned,uint} context)
{
    Owned* input = background::access{Owned,uint}(context)!.input;
    input.gate.entered.set()!;
    while (!context.cancelled()!) thread::yield();
    check(input.id == 10, "Running session input retained until callback returns"); context.complete(input.id)!;
}
fn void? skip(background::Context{Owned,uint} context)
{
    (void)atomic::fetch_add(&queued_calls, (uint)1); context.complete(1)!;
}
struct Capture { gpui::Dedicated owner; uint value; }
fn void Capture.dispose(&self) { if (self.owner.app) self.owner.release()!!; *self = {}; }
fn void? captured_owner(background::Context{Capture,uint} context)
{
    Capture* capture = background::access{Capture,uint}(context)!.input;
    context.complete(capture.value)!;
}
fn void run()
{
    main_thread = platform::thread_id();
    gpui::App* app = mem::new(gpui::App); app.init()!!;
    gpui::Dedicated session = gpui::open_dedicated(app)!!; gpui::Dedicated copied = session;
    gpui::Dedicated cloned = session.clone()!!;
    gpui::Dedicated moved = cloned.take();
    check(!cloned.app && moved.status()!!.owners == 2, "Explicit take transfers handle without retaining"); cloned = moved.take();
    check(session.status()!!.owners == 2, "Explicit clone allocates independent session lease");
    check(@fault_is(app.close(), ownership::OWNERS_REMAIN) && @fault_is(app.shutdown_background(), ownership::OWNERS_REMAIN), "App and background shutdown precheck live dedicated leases");
    Task task = background::spawn_on{Input,uint}(session, {.delta=3,.probe=session}, &add)!!; finish(app, task);
    check(task.take_result()!! == 3, "First session job initializes its thread-local state"); task.release()!!;
    uint thread_id = session.status()!!.thread;
    session.release()!!;
    check(@fault_is(copied.status(), gpui::STALE_DEDICATED) && cloned.status()!!.owners == 1, "Assignment aliases consumed lease while explicit clone survives");
    task = background::spawn_on{Input,uint}(cloned, {.delta=5}, &add)!!; finish(app, task);
    check(task.read_result()!! == 8 && cloned.status()!!.thread == thread_id, "Repeated jobs retain thread affinity and TLS state");
    cloned.cancel()!!;
    check(cloned.status()!!.phase == gpui::DedicatedPhase.CLOSED && task.read_result()!! == 8, "Ready task result survives joined session close");
    Owned source = {.id=1};
    check(@fault_is(background::adopt_on{Owned,uint}(cloned, &source, &skip), gpui::DEDICATED_CLOSED) && source.id == 1, "Closed session rejects source transfer");
    source.dispose(); task.release()!!; cloned.release()!!;
    check(!app.background.pool_prepared && !app.background.drainers, "Dedicated jobs consume no shared-pool worker");

    session = gpui::open_dedicated(app)!!; gpui::Dedicated other = gpui::open_dedicated(app)!!;
    task = background::spawn_on{Input,uint}(session, {.delta=1}, &add)!!;
    Task separate = background::spawn_on{Input,uint}(other, {.delta=7}, &add)!!;
    finish(app, task); finish(app, separate);
    check(task.take_result()!! == 1 && separate.take_result()!! == 7 && session.status()!!.thread != other.status()!!.thread, "Concurrent sessions have distinct native threads and independent TLS");
    task.release()!!; separate.release()!!; other.release()!!;
    gpui::Dedicated wrong = session; gpui::App* foreign = mem::new(gpui::App); foreign.init()!!; wrong.app = foreign;
    check(@fault_is(wrong.status(), gpui::STALE_DEDICATED), "Wrong app cannot validate session authority"); foreign.close()!!; mem::free(foreign);
    session.release()!!;

    // Gate the one session thread, then admit a FIFO burst and inspect checked
    // queue identity without letting the worker observe the corrupted fixture.
    session = gpui::open_dedicated(app)!!; Gate gate; gate.open();
    Task held = background::spawn_on{Input,uint}(session, {.gate=&gate}, &add)!!;
    check(gate.entered.wait(5000)!!, "Session FIFO gate entered"); Task[5] queued;
    foreach (&entry : queued) *entry = background::spawn_on{Input,uint}(session, {.delta=1}, &add)!!;
    gpui::DedicatedState* state = gpui::dedicated_slot(session)!!; gpui::BackgroundEngine* engine = app.background;
    engine.mx.lock()!!;
    gpui::BackgroundReady saved = state.ready.entries[state.ready.start]; uint count = state.ready.count;
    state.ready.entries[state.ready.start].generation++;
    check(@fault_is(gpui::claim_dedicated(state), gpui::INVALID_BACKGROUND_QUEUE) && state.ready.count == count, "Stale session queue generation rejects before pop");
    state.ready.entries[state.ready.start] = saved;
    gpui::BackgroundReadyState shared = engine.ready;
    engine.ready = {}; engine.ready.count = 1; engine.ready.lanes[1].count = 1; engine.ready.lanes[1].entries[0] = saved;
    check(@fault_is(gpui::claim_background_ready(engine), gpui::INVALID_BACKGROUND_QUEUE), "Shared pool cannot claim a session job");
    engine.ready = shared; engine.mx.unlock();
    engine.mx.lock()!!; uint start = state.ready.start; state.ready.start = gpui::LIMIT; engine.mx.unlock();
    source = {.id=2}; uint effects = app.effect_count;
    check(@fault_is(background::adopt_on{Owned,uint}(session, &source, &skip), gpui::INVALID_BACKGROUND_QUEUE) &&
        source.id == 2 && app.effect_count == effects, "Failed session queue admission preserves staged owned source and effects");
    engine.mx.lock()!!; state.ready.start = start; engine.mx.unlock(); source.dispose();
    gate.proceed.set()!!;
    foreach (i, &entry : queued) { finish(app, *entry); check(entry.take_result()!! == i + 1, "Observable TLS increments preserve FIFO across jobs"); entry.release()!!; }
    finish(app, held); held.release()!!; gate.close(); session.release()!!;

    // All leases and native session slots are bounded and reusable.
    session = gpui::open_dedicated(app)!!; gpui::Dedicated[63] owners;
    foreach (&owner : owners) *owner = session.clone()!!;
    check(@fault_is(session.clone(), gpui::CAPACITY), "All 64 session handle leases occupied");
    foreach (&owner : owners) owner.release()!!;
    gpui::Dedicated old = session; session.release()!!;
    gpui::Dedicated[8] sessions;
    foreach (&entry : sessions) *entry = gpui::open_dedicated(app)!!;
    check(@fault_is(gpui::open_dedicated(app), gpui::CAPACITY) && @fault_is(old.status(), gpui::STALE_DEDICATED), "Eight native session slots bounded, old lease cannot alias reuse");
    foreach (&entry : sessions) entry.release()!!;
    engine = app.background; ulong[8] generations = engine.session_generations;
    engine.mx.lock()!!; foreach (&generation : engine.session_generations) *generation = ulong::max; engine.mx.unlock();
    check(@fault_is(gpui::open_dedicated(app), gpui::GENERATION_EXHAUSTED), "Session generations reject wrap before native creation");
    engine.mx.lock()!!; engine.session_generations = generations;
    gpui::DedicatedLease[64] leases = engine.dedicated_leases;
    foreach (&lease : engine.dedicated_leases) lease.generation = ulong::max; engine.mx.unlock();
    check(@fault_is(gpui::open_dedicated(app), gpui::GENERATION_EXHAUSTED), "Session lease generations reject wrap before publication");
    engine.mx.lock()!!; engine.dedicated_leases = leases; engine.mx.unlock();
    app.shutdown_background()!!; session = gpui::open_dedicated(app)!!;
    check(@fault_is(old.status(), gpui::STALE_DEDICATED), "Engine restart cannot revive previous session handle"); session.release()!!;
    app.close()!!; mem::free(app);

    app = background_timer_checks::fake_app(); session = gpui::open_dedicated(app)!!;
    Control control = {.waiting=wake::open()!!};
    task = background::spawn_future_on{FutureState,uint}(session, {.control=&control}, &future)!!;
    check(control.waiting.wait(5000)!!, "Session future self-wakes then waits on timer"); background_future_checks::dormant(app, task);
    background_timer_checks::advance(app, 200); thread::Thread producer; producer.create(&wake_foreign, &control.waker)!!;
    (void)producer.join()!!; finish(app, task);
    check(task.take_result()!! == session.status()!!.thread && control.polls == 3, "Self/external/timer polls stay on dedicated thread");
    gpui::BackgroundWaker old_waker = control.waker;
    task.release()!!; session.release()!!; check(!old_waker.wake()!!, "Closed session retires stale job wakes"); control.waiting.close(); app.close()!!; mem::free(app);

    app = mem::new(gpui::App); app.init()!!; session = gpui::open_dedicated(app)!!; gate.open();
    source = {.id=10,.gate=&gate}; drops = 0; queued_calls = 0;
    Task running = background::adopt_on{Owned,uint}(session, &source, &cooperate)!!;
    check(gate.entered.wait(5000)!!, "Owned running session callback enters");
    Task[63] pending;
    foreach (i, &entry : pending) { source = {.id=(uint)i + 100}; *entry = background::adopt_on{Owned,uint}(session, &source, &skip)!!; }
    source = {.id=999};
    check(@fault_is(background::adopt_on{Owned,uint}(session, &source, &skip), gpui::CAPACITY) && source.id == 999 && !drops, "Full session job admission preserves caller and running input");
    session.cancel()!!;
    check(session.status()!!.phase == gpui::DedicatedPhase.CLOSED && drops == 64 && queued_calls == 0, "Close joins running callback, skips queued user work and disposes all input on main");
    check(running.status()!!.phase == gpui::TaskPhase.CANCELLED, "Session cancellation remains observable on task");
    running.release()!!; foreach (&entry : pending) entry.release()!!;
    source.dispose(); check(drops == 65, "Rejected input stays explicitly caller-owned");
    session.release()!!; gate.close(); app.close()!!; mem::free(app);

    app = mem::new(gpui::App); app.init()!!; session = gpui::open_dedicated(app)!!; gate.open();
    source = {.id=10,.gate=&gate}; drops = 0;
    running = background::adopt_on{Owned,uint}(session, &source, &cooperate)!!;
    check(gate.entered.wait(5000)!!, "Last-release session callback enters"); copied = session;
    session.release()!!;
    check(drops == 1 && running.status()!!.phase == gpui::TaskPhase.CANCELLED && @fault_is(copied.status(), gpui::STALE_DEDICATED),
        "Last session release cancels and joins before freeing record");
    running.release()!!; gate.close(); app.close()!!; mem::free(app);

    // A completed owned input can hold the final independent session lease.
    // Its main-thread disposer closes the idle worker while the garbage record
    // still pins the session, then the final job reference retires that record.
    app = mem::new(gpui::App); app.init()!!; session = gpui::open_dedicated(app)!!;
    Capture capture = {.owner=session.clone()!!,.value=42};
    task = background::adopt_on{Capture,uint}(session, &capture, &captured_owner)!!;
    check(!capture.owner.app, "Owned input explicitly adopts captured session lease"); session.release()!!; finish(app, task);
    check(task.take_result()!! == 42 && !app.background.live_dedicated_leases, "Final captured lease releases during input disposal without freeing pinned session early");
    foreach (entry : app.background.sessions) check(!entry, "Final job reference reclaims joined session");
    task.release()!!; app.close()!!; mem::free(app);
    io::printn("Dedicated V94 checks passed: real session affinity/TLS/FIFO, explicit leases, timer/external wakes, bounded admission and joined cancellation");
}
