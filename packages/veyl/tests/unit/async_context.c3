// W1.5 1.5C + 2C: AsyncApp / AsyncWindowContext checked upgrades, window-bound
// foreground tasks, foreground lanes, block_with_timeout and num_cpus.
// Synthetic CPU retained windows only; no native window qualification.
module async_context_checks;
import gpui @public, gpui::entity, gpui::future, gpui::tasks, gpui::background @public, gpui::window_future;
import ui, ui::elements, ui::view, ui::views, ui::windows @public;
import platform, std::thread, std::time, std::time::clock, std::io, libc;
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

fn void run()
{
    app_upgrade_is_checked();
    background_hop_runs_on_main_thread();
    foreground_lanes();
    block_with_timeout_and_cpus();
    window_tasks_end_with_window();
}
