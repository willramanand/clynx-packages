// W1.5 1.5C + 2C: AsyncApp / AsyncWindowContext checked upgrades, window-bound
// foreground tasks, foreground lanes, block_with_timeout and num_cpus.
// Synthetic CPU retained windows only; no native window qualification.
module async_context_checks;
import gpui @public, gpui::entity, gpui::future, gpui::tasks, gpui::background @public, gpui::window_future;
import ui, ui::elements, ui::view, ui::views, ui::windows @public;
import platform, platform::application @public, std::thread, std::time, std::time::clock, std::io, std::atomic, libc;
alias rt = module platform::application;
alias w = module ui::windows;
alias e = module ui::elements;
alias UintTask = tasks::Task{uint};

fn void check(bool value, String message)
{ if (!value) { io::eprintfn("ASYNC CONTEXT CHECK FAILED: %s", message); libc::exit(1); } }
macro bool @fault_is(#expression, fault expected)
{ if (catch error = #expression) return error == expected; return false; }
// Portable backend ticks are frozen; timer-driven checks inject a real clock.
fn ulong real_ms() => (ulong)clock::now() / 1_000_000;
macro bool @fails(#expression) { if (catch error = #expression) return true; return false; }

// --- AsyncApp upgrade -------------------------------------------------------
fn void app_upgrade_is_checked()
{
    gpui::App* app = mem::new(gpui::App); app.init()!!;
    gpui::AsyncApp cx = app.to_async()!!;
    check(cx.app()!! == app, "Live AsyncApp upgrades to its App");
    gpui::AsyncApp again = app.to_async()!!;
    check(again.slot == cx.slot && again.generation == cx.generation, "Repeated to_async reuses one directory entry");
    uint bodies = 0;
    cx.@update(; gpui::App* inner) { check(inner == app, "Update body sees the App"); bodies++; }!!;
    check(bodies == 1, "Live update runs once");
    cx.refresh()!!;
    check(@fault_is(((gpui::AsyncApp){}).app(), gpui::APP_CLOSED), "Empty AsyncApp never upgrades");
    app.close()!!;
    check(@fault_is(cx.app(), gpui::APP_CLOSED), "Closed App upgrade fails");
    check(@fault_is(cx.@update(; gpui::App* inner) { bodies++; }, gpui::APP_CLOSED) && bodies == 1, "Closed App update body never runs");
    check(@fault_is(app.to_async(), gpui::APP_CLOSED), "Closed App cannot mint AsyncApp");
    mem::free(app);
    // Directory holds no App pointer after close: freed storage is never read.
    check(@fault_is(cx.app(), gpui::APP_CLOSED), "Freed App upgrade fails without dereference");
    gpui::App* next = mem::new(gpui::App); next.init()!!;
    gpui::AsyncApp fresh = next.to_async()!!;
    check(!(fresh.slot == cx.slot && fresh.generation == cx.generation), "Reused entry gets a new generation");
    check(@fault_is(cx.app(), gpui::APP_CLOSED) && fresh.app()!! == next, "Old handle stays stale after reuse");
    next.close()!!; mem::free(next);
    // Free-without-close reuse at one address: init scrubs the stale entry and
    // the identity recheck rejects the old handle.
    gpui::App* reused = mem::new(gpui::App); reused.init()!!;
    gpui::AsyncApp before = reused.to_async()!!;
    gpui::App saved = *reused;
    *reused = {}; reused.init()!!;
    check(@fault_is(before.app(), gpui::APP_CLOSED), "Handle to an App re-initialized in place fails");
    check(reused.to_async()!!.app()!! == reused, "Re-initialized App mints a fresh handle");
    reused.close()!!;
    *reused = saved; reused.close()!!; mem::free(reused);
}

// --- Runtime.to_async (ApplicationHandle counterpart) -------------------------
fn void? fake_quit() {}
fn void runtime_to_async()
{
    gpui::App* core = mem::new(gpui::App); defer mem::free(core); core.init()!!;
    rt::Runtime runtime; rt::init_driver(&runtime, core, &fake_quit)!!;
    gpui::AsyncApp cx = runtime.to_async()!!;
    check(cx.app()!! == core, "Runtime.to_async upgrades to its App");
    runtime.close()!!;
    check(@fails(runtime.to_async()), "Closed Runtime cannot mint AsyncApp");
    check(cx.app()!! == core, "AsyncApp outlives its Runtime while the App lives");
    core.close()!!;
    check(@fault_is(cx.app(), gpui::APP_CLOSED), "Runtime handle fails after App close");
}

// --- Background -> foreground hop --------------------------------------------
struct HopInput { gpui::AsyncApp cx; uint value; }
fault worker_upgrade;
uint worker_thread, main_thread, hop_thread;
fn void? hop_compute(background::Context{HopInput, uint} context)
{
    HopInput input = context.read()!;
    worker_thread = platform::thread_id();
    if (catch error = input.cx.app()) worker_upgrade = error;
    context.complete(input.value * 2)!;
}
struct HopState { UintTask source; gpui::AsyncApp cx; }
fn gpui::TaskPoll? hop_await(future::Context{HopState, uint} context)
{
    HopState state = context.read()!;
    if (!state.source.is_finished()!)
    { (void)state.source.register_waker(context.waker()!)!; return gpui::TaskPoll.PENDING; }
    gpui::App* app = state.cx.app()!;
    hop_thread = platform::thread_id();
    check(app == context.app()!, "Foreground upgrade matches polling App");
    gpui::AsyncApp derived = context.to_async()!;
    check(derived.app()! == app, "Poll context derives the same AsyncApp");
    context.complete(state.source.read_result()! + 1)!; return gpui::TaskPoll.READY;
}
fn void background_hop_runs_on_main_thread()
{
    main_thread = platform::thread_id();
    gpui::App* app = mem::new(gpui::App); defer mem::free(app); app.init()!!;
    gpui::AsyncApp cx = app.to_async()!!;
    UintTask job = background::spawn{HopInput, uint}(app, {cx, 20}, &hop_compute)!!;
    // AsyncApp is an origin: spawn through it (pinned AsyncApp::spawn).
    UintTask hop = future::spawn{HopState, uint}(cx, {job, cx}, &hop_await)!!;
    check(hop.block_with_timeout(5000)!! == 41, "Foreground resumes with worker result");
    check(worker_thread != main_thread && worker_thread != 0, "Work ran on a worker thread");
    check(worker_upgrade == gpui::WRONG_THREAD, "Worker-thread upgrade is rejected, not dereferenced");
    check(hop_thread == main_thread, "Hop continuation polls on the App thread");
    job.release()!!; hop.release()!!;
    app.shutdown_background()!!; app.close()!!;
}

// --- Foreground lanes ---------------------------------------------------------
uint[8] order; uint order_count;
fn gpui::TaskPoll? record(future::Context{uint, uint} context)
{
    uint id = context.read()!; order[order_count++] = id;
    context.complete(id)!; return gpui::TaskPoll.READY;
}
fn void foreground_lanes()
{
    gpui::App* app = mem::new(gpui::App); defer mem::free(app); app.init()!!;
    order_count = 0;
    UintTask idle = future::spawn_when_idle{uint, uint}(app, 1, &record, 10)!!;
    UintTask normal = future::spawn{uint, uint}(app, 2, &record)!!;
    UintTask low = future::spawn_with_priority{uint, uint}(app, gpui::Priority.LOW, 3, &record)!!;
    UintTask high = future::spawn_with_priority{uint, uint}(app, gpui::Priority.HIGH, 4, &record)!!;
    (void)app.flush()!!;
    check(order_count == 4, "Every lane polls within its batch");
    check(order[0] == 2 && order[1] == 3 && order[2] == 4, "Foreground priority ignored: FIFO as pinned");
    check(order[3] == 1, "Idle task polls after the batch's other tasks");
    check(@fault_is(app.idle_time_remaining(), gpui::IDLE_TIME_UNMETERED), "Windows idle time is unmetered");
    idle.release()!!; normal.release()!!; low.release()!!; high.release()!!;
    app.close()!!;
}
fn void? record_deferred(gpui::deferred_app::View{uint} capture, gpui::App* app) { order[order_count++] = 5; }
fn void idle_after_batch_effects()
{
    gpui::App* app = mem::new(gpui::App); defer mem::free(app); app.init()!!;
    order_count = 0;
    UintTask idle = future::spawn_when_idle{uint, uint}(app, 1, &record)!!;
    (void)gpui::deferred_app::schedule{uint}(app, 0, &record_deferred)!!;
    UintTask normal = future::spawn{uint, uint}(app, 2, &record)!!;
    (void)app.flush()!!;
    check(order_count == 3, "Every effect ran in its batch");
    check(order[0] == 5 && order[1] == 2, "Non-idle effects keep their order");
    check(order[2] == 1, "Idle task runs after the batch's other effects");
    idle.release()!!; normal.release()!!;
    app.close()!!;
}

// --- block_with_timeout / num_cpus -------------------------------------------
fn gpui::TaskPoll? never(future::Context{uint, uint} context) { (void)context.read()!; return gpui::TaskPoll.PENDING; }
fn gpui::TaskPoll? nap(future::Context{uint, uint} context)
{
    uint step = context.read()!;
    if (!step) { context.set(1)!; context.sleep_for(15)!; return gpui::TaskPoll.PENDING; }
    context.complete(7)!; return gpui::TaskPoll.READY;
}
fn gpui::TaskPoll? nested_block(future::Context{UintTask, uint} context)
{
    UintTask inner = context.read()!;
    check(@fault_is(inner.block_with_timeout(10), gpui::REENTRANT_FLUSH), "Blocking inside a poll is rejected");
    context.complete(0)!; return gpui::TaskPoll.READY;
}
fn void block_with_timeout_and_cpus()
{
    gpui::App* app = mem::new(gpui::App); defer mem::free(app); app.init(&real_ms)!!;
    UintTask stuck = future::spawn{uint, uint}(app, 0, &never)!!;
    time::Clock started = clock::now();
    check(@fault_is(stuck.block_with_timeout(40), gpui::TASK_TIMED_OUT), "Unfinished task times out");
    ulong elapsed = (ulong)started.to_now() / 1_000_000;
    check(elapsed >= 40 && elapsed < 2000, "Timeout returns near its deadline");
    check(!stuck.is_finished()!!, "Timed-out task stays pending and owned");
    UintTask napping = future::spawn{uint, uint}(app, 0, &nap)!!;
    check(napping.block_with_timeout(5000)!! == 7, "Timer-driven task completes while blocked");
    UintTask ready = future::spawn{uint, uint}(app, 9, &record)!!;
    check(ready.block_with_timeout(0)!! == 9, "Zero timeout still flushes once for a ready task");
    ready.release()!!;
    UintTask outer = future::spawn{UintTask, uint}(app, stuck, &nested_block)!!;
    (void)app.flush()!!;
    check(outer.is_finished()!!, "Nested block check ran");
    stuck.release()!!; napping.release()!!; outer.release()!!;
    check(gpui::num_cpus() > 0 && app.num_cpus()!! == gpui::num_cpus(), "num_cpus reports at least one CPU");
    app.close()!!;
}

// --- Window-bound tasks --------------------------------------------------------
struct Model { uint value; }
fn void? render(gpui::entity::Context{Model} model, e::ComposeContext builder) { (void)builder.add(e::box((e::Key)1, 10))!; }
struct WindowFixture
{
    gpui::App app;
    gpui::entity::Store{Model} models;
    gpui::entity::Entity{Model} model;
    ui::views::Registry views;
    w::Registry windows;
}
fn void WindowFixture.init(&self)
{
    self.app.init(&real_ms)!!; self.models.init(&self.app)!!; self.model = self.models.new({1})!!;
    self.views.init(&self.app)!!; self.windows.init(&self.app)!!;
}
fn w::AnyWindowHandle WindowFixture.open(&self)
{
    ui::view::View{Model} root = ui::view::clone_entity{Model}(&self.app, self.model, &render)!!;
    ui::views::AnyView erased = ui::view::erase{Model}(&self.views, &root)!!;
    return self.windows.create(&erased)!!;
}
uint window_polls; bool window_seen;
fn gpui::TaskPoll? window_tick(future::Context{uint, uint} context)
{
    (void)context.read()!; window_polls++;
    w::AsyncWindowContext bound = window_future::window{uint, uint}(context)!;
    window_seen = bound.is_open();
    context.sleep_for(5)!; return gpui::TaskPoll.PENDING;
}
fn void window_tasks_end_with_window()
{
    WindowFixture* f = mem::new(WindowFixture); defer mem::free(f); f.init();
    w::AnyWindowHandle first = f.open(); w::AnyWindowHandle second = f.open();
    w::AsyncWindowContext cx; UintTask bound; UintTask other; UintTask plain;
    first.@update(&f.app; w::Context window)
    {
        cx = window.to_async()!!;
        bound = window_future::spawn{uint, uint}(window, 0, &window_tick)!!;
        plain = future::spawn{uint, uint}(&f.app, 0, &never)!!;
    }!!;
    second.@update(&f.app; w::Context window)
    { other = window_future::spawn_with_priority{uint, uint}(window, gpui::Priority.HIGH, 0, &window_tick)!!; }!!;
    check(cx.window_handle().id.equals(first.id), "AsyncWindowContext keeps its window");
    window_polls = 0; (void)f.app.flush()!!;
    check(window_polls == 2 && window_seen, "Bound tasks poll and see their window");
    uint bodies = 0;
    cx.@update(; w::Context window) { bodies++; }!!;
    check(bodies == 1 && cx.is_open(), "Live window update runs");
    first.remove()!!;
    check(bound.status()!!.phase == gpui::TaskPhase.CANCELLED, "Window close cancels its bound task");
    check(!other.is_finished()!! && !plain.is_finished()!!, "Other window and unbound tasks survive");
    check(@fault_is(cx.@update(; w::Context window) { bodies++; }, w::STALE_WINDOW) && bodies == 1, "Closed window update fails without running");
    check(!cx.is_open(), "Closed window reports closed");
    window_polls = 0;
    thread::sleep_ms(20)!!; (void)f.app.flush()!!; thread::sleep_ms(20)!!; (void)f.app.flush()!!;
    check(window_polls >= 1 && window_polls <= 2, "Only the open window's task keeps polling");
    uint before = window_polls;
    second.remove()!!;
    thread::sleep_ms(20)!!; (void)f.app.flush()!!;
    check(window_polls == before, "No poll runs after window close");
    check(@fault_is(bound.take_result(), gpui::TASK_CANCELLED), "Cancelled window task reports cancellation");
    check(@fails(window_future::spawn{uint, uint}((w::Context){}, 0, &window_tick)), "Spawn needs a live window context");
    bound.release()!!; other.release()!!; plain.release()!!; (void)f.app.flush()!!;
    f.windows.close()!!; f.views.close()!!; f.model.release()!!; f.models.close()!!;
    f.app.close()!!;
    check(@fault_is(cx.@update(; w::Context window) { bodies++; }, gpui::APP_CLOSED) && bodies == 1, "Closed App fails window update first");
}

// --- Window removal from inside / before a bound poll ---------------------------
uint owned_disposed;
struct OwnedState { uint tag; }
fn void OwnedState.dispose(&self) { owned_disposed++; }
uint self_polls; bool self_removed;
fn gpui::TaskPoll? remove_own_window(future::Context{OwnedState, uint} context)
{
    self_polls++;
    w::AsyncWindowContext bound = window_future::window{OwnedState, uint}(context)!;
    bound.@update(; w::Context window) { window.remove_window()!!; }!;
    self_removed = !bound.is_open();
    // The slot is already cancelled; later poll-side calls must stay harmless.
    (void)context.sleep_for(5);
    (void)context.complete(3);
    return gpui::TaskPoll.READY;
}
struct WaitState { UintTask source; }
fault waiter_saw;
uint waiter_polls;
fn gpui::TaskPoll? wait_cancel(future::Context{WaitState, uint} context)
{
    WaitState state = context.read()!; waiter_polls++;
    if (!state.source.is_finished()!)
    { (void)state.source.register_waker(context.waker()!)!; return gpui::TaskPoll.PENDING; }
    if (catch error = state.source.read_result()) waiter_saw = error;
    context.complete(0)!; return gpui::TaskPoll.READY;
}
uint watch_disposed; bool watch_open_in_dispose, watch_update_stale;
struct WatchState { w::AsyncWindowContext cx; }
fn void WatchState.dispose(&self)
{
    watch_disposed++; watch_open_in_dispose = self.cx.is_open();
    watch_update_stale = @fault_is(self.cx.@update(; w::Context window) {}, w::STALE_WINDOW);
}
uint nested_disposed; bool nested_a_open_in_b;
w::AnyWindowHandle nested_b; w::AsyncWindowContext nested_a_cx;
struct NestedState { w::AsyncWindowContext cx; bool outer; }
fn void NestedState.dispose(&self)
{
    nested_disposed++;
    if (self.outer) { nested_b.remove()!!; }
    else { nested_a_open_in_b = nested_a_cx.is_open() || self.cx.is_open(); }
}
fn gpui::TaskPoll? nested_poll(future::Context{NestedState, uint} context) => gpui::TaskPoll.PENDING;
fn gpui::TaskPoll? watch_poll(future::Context{WatchState, uint} context) => gpui::TaskPoll.PENDING;
fn void window_removed_by_bound_poll()
{
    WindowFixture* f = mem::new(WindowFixture); defer mem::free(f); f.init();
    w::AnyWindowHandle win = f.open();
    UintTask bound; owned_disposed = 0; self_polls = 0; self_removed = false;
    win.@update(&f.app; w::Context window)
    { OwnedState state = {1}; bound = window_future::adopt{OwnedState, uint}(window, &state, &remove_own_window)!!; }!!;
    UintTask waiter = future::spawn{WaitState, uint}(&f.app, {bound}, &wait_cancel)!!;
    waiter_saw = {}; waiter_polls = 0;
    (void)f.app.flush()!!;
    check(self_polls == 1 && self_removed, "Bound poll removed its own window");
    check(bound.status()!!.phase == gpui::TaskPhase.CANCELLED, "Self-removal cancels the polling task");
    check(owned_disposed == 1, "Cancelled bound state disposed exactly once");
    thread::sleep_ms(20)!!; (void)f.app.flush()!!; (void)f.app.flush()!!;
    check(self_polls == 1 && owned_disposed == 1, "No poll after self-removal; no double dispose");
    check(waiter.is_finished()!! && waiter_saw == gpui::TASK_CANCELLED, "Waiter woken with TASK_CANCELLED");
    check(@fault_is(bound.take_result(), gpui::TASK_CANCELLED), "Late complete does not publish a result");
    bound.release()!!; waiter.release()!!;
    // Removal before the first poll.
    w::AnyWindowHandle early = f.open(); UintTask unpolled; self_polls = 0; owned_disposed = 0;
    early.@update(&f.app; w::Context window)
    { OwnedState state = {2}; unpolled = window_future::adopt{OwnedState, uint}(window, &state, &remove_own_window)!!; }!!;
    early.remove()!!;
    check(unpolled.status()!!.phase == gpui::TaskPhase.CANCELLED && owned_disposed == 1, "Removal before first poll cancels and disposes");
    (void)f.app.flush()!!;
    check(self_polls == 0 && owned_disposed == 1, "Unpolled task never polls after removal");
    unpolled.release()!!; (void)f.app.flush()!!;
    // Dispose during retirement sees the window closed.
    w::AnyWindowHandle watched = f.open(); UintTask watching; watch_disposed = 0;
    watched.@update(&f.app; w::Context window)
    { WatchState state = {window.to_async()!!}; watching = window_future::adopt{WatchState, uint}(window, &state, &watch_poll)!!; }!!;
    watched.remove()!!;
    check(watch_disposed == 1 && !watch_open_in_dispose && watch_update_stale, "Dispose during retirement sees the window closed");
    watching.release()!!; (void)f.app.flush()!!;
    // Nested retirement across registries: disposing window A's task removes
    // window B (another registry); A still reports closed while B retires.
    w::Registry* others = mem::new(w::Registry); defer mem::free(others); others.init(&f.app)!!;
    ui::view::View{Model} other_root = ui::view::clone_entity{Model}(&f.app, f.model, &render)!!;
    ui::views::AnyView other_erased = ui::view::erase{Model}(&f.views, &other_root)!!;
    nested_b = others.create(&other_erased)!!;
    w::AnyWindowHandle nested_a = f.open(); UintTask task_a; UintTask task_b;
    nested_b.@update(&f.app; w::Context window)
    { NestedState state = {window.to_async()!!, false}; task_b = window_future::adopt{NestedState, uint}(window, &state, &nested_poll)!!; }!!;
    nested_a.@update(&f.app; w::Context window)
    {
        nested_a_cx = window.to_async()!!;
        NestedState state = {nested_a_cx, true}; task_a = window_future::adopt{NestedState, uint}(window, &state, &nested_poll)!!;
    }!!;
    nested_disposed = 0; nested_a_open_in_b = true;
    nested_a.remove()!!;
    check(nested_disposed == 2 && !nested_a_open_in_b, "Outer window stays closed during nested retirement");
    check(!nested_a_cx.is_open(), "Outer window closed after nested retirement");
    task_a.release()!!; task_b.release()!!; (void)f.app.flush()!!;
    others.close()!!;
    f.windows.close()!!; f.views.close()!!; f.model.release()!!; f.models.close()!!;
    f.app.close()!!;
}

// --- Realtime thread ---------------------------------------------------------------
Atomic{uint} rt_loops;
Atomic{bool} rt_was_realtime;
fn void realtime_body(gpui::RealtimeContext context)
{
    rt_was_realtime.store(platform::current_thread_realtime());
    while (!context.stopping()) { rt_loops.add(1); thread::sleep_ms(1)!!; }
}
fault rt_self_join; Atomic{bool} rt_self_tried;
fn void self_joiner(gpui::RealtimeContext context)
{
    if (catch error = context.thread().join()) rt_self_join = error;
    rt_self_tried.store(true);
    while (!context.stopping()) thread::sleep_ms(1)!!;
}
gpui::RealtimeThread rt_raced; Atomic{bool} rt_stopper_done;
fn int stop_until_stale(void* unused)
{
    for (;;)
    {
        if (catch error = rt_raced.request_stop()) { rt_stopper_done.store(error == gpui::REALTIME_STOPPED); return 0; }
    }
}
fn void realtime_thread()
{
    rt_loops.store(0); rt_was_realtime.store(false);
    gpui::RealtimeThread worker = gpui::spawn_realtime(&realtime_body)!!;
    for (uint i = 0; i < 2000 && rt_loops.load() < 3; i++) thread::sleep_ms(1)!!;
    check(rt_loops.load() >= 3, "Realtime thread runs");
    worker.request_stop()!!;
    bool elevated = worker.join()!!;
    check(elevated == platform::realtime_threads_supported(), "Realtime elevation matches backend support");
    check(rt_was_realtime.load() == platform::realtime_threads_supported(), "Thread priority observed TIME_CRITICAL where supported");
    check(@fault_is(worker.join(), gpui::REALTIME_STOPPED), "Joined handle is spent");
    // Copies share one checked handle: one join wins, the rest are stale.
    rt_loops.store(0);
    gpui::RealtimeThread first = gpui::spawn_realtime(&realtime_body)!!;
    gpui::RealtimeThread copy = first;
    (void)first.join()!!;
    check(@fault_is(copy.request_stop(), gpui::REALTIME_STOPPED), "Stop through a joined copy is rejected");
    check(@fault_is(copy.join(), gpui::REALTIME_STOPPED), "Join through a joined copy is rejected");
    // Join from the realtime thread itself is rejected, not a deadlock.
    rt_self_join = {};
    gpui::RealtimeThread selfish = gpui::spawn_realtime(&self_joiner)!!;
    for (uint i = 0; i < 2000 && !rt_self_tried.load(); i++) thread::sleep_ms(1)!!;
    (void)selfish.join()!!;
    check(rt_self_join == gpui::REALTIME_SELF_JOIN, "Self-join rejected");
    // Stop racing join from another thread: never touches freed state.
    for (uint round = 0; round < 8; round++)
    {
        gpui::RealtimeThread raced = gpui::spawn_realtime(&realtime_body)!!;
        rt_raced = raced; rt_stopper_done.store(false);
        thread::Thread stopper; stopper.create(&stop_until_stale, null)!!;
        (void)raced.join()!!;
        (void)stopper.join()!!;
        check(rt_stopper_done.load(), "Racing stopper sees REALTIME_STOPPED after join");
    }
    check(@fails(gpui::spawn_realtime(null)), "Realtime spawn needs a callback");
    check(@fails(gpui::validate_background_priority(gpui::Priority.REALTIME_AUDIO)), "Queued spawns reject REALTIME_AUDIO");
}

fn void run()
{
    app_upgrade_is_checked();
    background_hop_runs_on_main_thread();
    foreground_lanes();
    block_with_timeout_and_cpus();
    window_tasks_end_with_window();
    runtime_to_async();
    idle_after_batch_effects();
    window_removed_by_bound_poll();
    realtime_thread();
}
