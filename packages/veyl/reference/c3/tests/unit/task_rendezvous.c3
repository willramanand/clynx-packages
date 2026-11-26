module rendezvous_checks;
import gpui @public, gpui::task_rendezvous @public, gpui::tasks, gpui::future, ownership, platform, platform::wake @public, std::thread, std::io, libc;
alias Task = tasks::Task{uint};
alias Pair = task_rendezvous::Pair{uint};
alias Sender = task_rendezvous::Sender{uint};
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("RENDEZVOUS CHECK FAILED: %s", message); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch err = #expression) return err == expected;
    return false;
}
uint main_thread, calls, drops;
gpui::Waker child_waker;
excuse { CHILD_FAILURE }
fn gpui::TaskPoll? dormant(future::Context{uint,uint} context)
{
    calls++; child_waker = context.waker()!;
    if (!context.read()!) return gpui::TaskPoll.PENDING;
    context.complete(context.read()!)!; return gpui::TaskPoll.READY;
}
fn gpui::TaskPoll? failure(future::Context{uint,uint} context) { return CHILD_FAILURE~; }
struct Resource { uint* value; }
fn Resource make(uint value) { Resource result = {mem::new(uint)}; *result.value = value; return result; }
fn void Resource.dispose(&self)
{
    if (!self.value) return;
    check(platform::thread_id() == main_thread, "Transferred results dispose on app thread");
    drops++; mem::free(self.value); *self = {};
}
fn void basic()
{
    gpui::App app; app.init()!!;
    Pair pair = task_rendezvous::create{uint}(&app)!!;
    Sender copied = pair.sender; Sender clone = pair.sender.clone()!!;
    pair.sender.release()!!;
    check(@fault_is(copied.status(), gpui::STALE_SENDER) && clone.status()!!.owners == 1, "Assignment aliases sender lease; explicit clone retains");
    pair.sender = clone.take(); check(!clone.token.directory, "Explicit sender take clears source");
    check(@fault_is(app.close(), ownership::OWNERS_REMAIN) && @fault_is(app.shutdown_background(), ownership::OWNERS_REMAIN), "Sender roots prevent app/engine teardown");
    check(app.flush()!! == 1 && !pair.task.is_finished()!!, "Receiver waits before delivery");
    Task child = tasks::ready{uint}(&app, 42)!!; Task observer = child.clone()!!;
    pair.sender.deliver(&child)!!;
    check(!child.token.app && pair.sender.status()!!.delivered && app.wait_background(0)!!, "One-shot publication transfers task lease and signals app");
    Task extra = tasks::ready{uint}(&app, 99)!!;
    check(@fault_is(pair.sender.deliver(&extra), gpui::ALREADY_DELIVERED) && extra.read_result()!! == 99, "Duplicate delivery preserves source task"); extra.release()!!;
    check(app.flush()!! == 1 && pair.task.read_result()!! == 42 && !app.wait_background(0)!!, "App pump forwards ready typed result and resets signal");
    check(@fault_is(observer.take_result(), gpui::RESULT_TAKEN), "Child result is transferred once across aliases"); observer.release()!!;
    pair.task.release()!!; Sender stale = pair.sender; pair.sender.release()!!;
    app.close()!!;
    check(@fault_is(stale.status(), gpui::STALE_SENDER), "Post-shutdown sender validates directory without app dereference");
}
fn void pending_and_faults()
{
    gpui::App app; app.init()!!; calls = 0;
    Pair pair = task_rendezvous::create{uint}(&app)!!;
    Task child = future::spawn{uint,uint}(&app, 0, &dormant)!!;
    Task controller = child.clone()!!; pair.sender.deliver(&child)!!;
    check(app.flush()!! == 2 && !pair.task.is_finished()!! && calls == 1, "Pending child registers dependency without busy polling");
    controller.cancel()!!;
    check(app.flush()!! == 1 && @fault_is(pair.task.take_result(), gpui::TASK_CANCELLED), "Child cancellation wakes and faults receiver");
    controller.release()!!; pair.task.release()!!; pair.sender.release()!!;
    pair = task_rendezvous::create{uint}(&app)!!;
    child = future::spawn{uint,uint}(&app, 7, &dormant)!!; pair.sender.deliver(&child)!!;
    check(app.flush()!! == 2 && !pair.task.is_finished()!!, "Ready child in same batch schedules receiver for next batch");
    check(app.flush()!! == 1 && pair.task.take_result()!! == 7, "Dependency forwards successful output");
    pair.task.release()!!; pair.sender.release()!!;
    pair = task_rendezvous::create{uint}(&app)!!;
    child = future::spawn{uint,uint}(&app, 0, &failure)!!; pair.sender.deliver(&child)!!;
    (void)app.flush()!!; (void)app.flush()!!;
    check(@fault_is(pair.task.take_result(), CHILD_FAILURE), "Child fault is retained by receiver"); pair.task.release()!!; pair.sender.release()!!;
    pair = task_rendezvous::create{uint}(&app)!!; pair.sender.release()!!;
    check(app.flush()!! == 1 && @fault_is(pair.task.take_result(), gpui::RENDEZVOUS_ABANDONED), "Last sender release fails undelivered receiver"); pair.task.release()!!;
    pair = task_rendezvous::create{uint}(&app)!!; child = tasks::ready{uint}(&app, 1)!!;
    (void)child.take_result()!!; pair.sender.deliver(&child)!!; (void)app.flush()!!;
    check(@fault_is(pair.task.take_result(), gpui::RESULT_TAKEN), "Already-taken source fails without output cast"); pair.task.release()!!; pair.sender.release()!!;
    app.close()!!;
}
fn void disposition()
{
    gpui::App app; app.init()!!; calls = 0;
    for (uint mode = 0; mode < 4; mode++)
    {
        Pair pair = task_rendezvous::create{uint}(&app)!!;
        Task child = future::spawn{uint,uint}(&app, 8, &dormant)!!;
        if (mode & 1) pair.sender.deliver(&child)!!;
        if (mode < 2) { pair.task.release()!!; }
        else { pair.task.detach()!!; }
        check(pair.sender.status()!!.phase == (mode < 2 ? gpui::HandoffPhase.CANCELLED : gpui::HandoffPhase.DETACHED), "Receiver disposition persists in transport");
        if (!(mode & 1)) pair.sender.deliver(&child)!!;
        pair.sender.release()!!;
        (void)app.flush()!!; (void)app.flush()!!;
        check(calls == (mode < 2 ? 0 : mode - 1), "Cancelled source skips callback; detached source executes once");
    }
    Pair pair = task_rendezvous::create{uint}(&app)!!;
    Task child = future::spawn{uint,uint}(&app, 0, &dormant)!!;
    Task observer = child.clone()!!; pair.sender.deliver(&child)!!; (void)app.flush()!!;
    pair.task.cancel()!!;
    check(observer.status()!!.phase == gpui::TaskPhase.PENDING, "Receiver cancellation releases only its child lease");
    observer.release()!!; pair.task.release()!!; pair.sender.release()!!; (void)app.flush()!!;
    drops = 0;
    for (uint mode = 0; mode < 3; mode++)
    {
        task_rendezvous::Pair{Resource} owned = task_rendezvous::create{Resource}(&app)!!;
        Resource resource = make(mode);
        tasks::Task{Resource} source = tasks::ready_adopt{Resource}(&app, &resource)!!;
        if (mode == 0) owned.task.release()!!;
        owned.sender.deliver(&source)!!; owned.sender.release()!!; (void)app.flush()!!;
        if (mode == 1) { Resource result = owned.task.take_result()!!; check(*result.value == mode, "Owned result transfers intact"); result.dispose(); }
        if (mode != 0) owned.task.release()!!;
        check(drops == mode + 1, "Owned result cleaned exactly once on cancellation, take or release");
    }
    app.close()!!;
}
struct Producer { Sender sender; Task child; wake::Signal gate; gpui::App* app; }
fn int produce(void* data)
{
    Producer* producer = data;
    check(producer.gate.wait(5000)!!, "Producer gate opens");
    check(platform::thread_id() != main_thread && @fault_is(producer.child.status(), gpui::WRONG_THREAD), "Task API remains app-thread checked");
    check(@fault_is(task_rendezvous::create{uint}(producer.app), gpui::WRONG_THREAD), "Worker producer cannot create app-owned receiver");
    producer.sender.deliver(&producer.child)!!;
    check(!producer.child.token.app, "Worker delivery clears transferred source");
    Sender clone = producer.sender.clone()!!; producer.sender.release()!!; clone.release()!!;
    return 0;
}
fn void threaded()
{
    gpui::App app; app.init()!!;
    for (uint mode = 0; mode < 3; mode++)
    {
        Pair pair = task_rendezvous::create{uint}(&app)!!;
        Producer producer = {pair.sender.take(), tasks::ready{uint}(&app, 80 + mode)!!, wake::open()!!, &app};
        thread::Thread thread; thread.create(&produce, &producer)!!;
        (void)app.flush()!!;
        if (mode == 1) pair.task.release()!!;
        if (mode == 2) pair.task.detach()!!;
        producer.gate.set()!!;
        check(app.wait_background(5000)!!, "Real producer delivery wakes blocked app");
        (void)thread.join()!!; (void)app.flush()!!;
        if (mode == 0) { check(pair.task.take_result()!! == 80, "Worker-delivered task result consumed on app thread"); pair.task.release()!!; }
        (void)app.flush()!!; producer.gate.close();
    }
    app.close()!!;
}
fn void identity_and_cycles()
{
    gpui::App app; gpui::App other; app.init()!!; other.init()!!;
    Pair pair = task_rendezvous::create{uint}(&app)!!;
    Task foreign = tasks::ready{uint}(&other, 9)!!;
    check(@fault_is(pair.sender.deliver(&foreign), gpui::WRONG_APP) && foreign.read_result()!! == 9 && !pair.sender.status()!!.delivered, "Wrong app rejects atomically"); foreign.release()!!;
    tasks::Task{ulong} wrong = tasks::ready{ulong}(&app, 5)!!;
    Task forged = {wrong.token}; wrong = {}; pair.sender.deliver(&forged)!!; (void)app.flush()!!;
    check(@fault_is(pair.task.take_result(), gpui::STALE_TASK), "Result type validates before cast; erased cleanup releases actual type"); pair.task.release()!!; pair.sender.release()!!;
    pair = task_rendezvous::create{uint}(&app)!!;
    Task self = pair.task.clone()!!; pair.sender.deliver(&self)!!; (void)app.flush()!!;
    check(@fault_is(pair.task.take_result(), gpui::RENDEZVOUS_CYCLE), "Self relay rejects and breaks internal lease cycle"); pair.task.release()!!; pair.sender.release()!!;
    Pair left = task_rendezvous::create{uint}(&app)!!; Pair right = task_rendezvous::create{uint}(&app)!!;
    Task left_source = left.task.clone()!!; Task right_source = right.task.clone()!!;
    left.sender.deliver(&right_source)!!; right.sender.deliver(&left_source)!!;
    (void)app.flush()!!; (void)app.flush()!!;
    check(@fault_is(left.task.take_result(), gpui::RENDEZVOUS_CYCLE) && @fault_is(right.task.take_result(), gpui::RENDEZVOUS_CYCLE), "Two-receiver relay cycle terminates and propagates error");
    left.task.release()!!; right.task.release()!!; left.sender.release()!!; right.sender.release()!!;
    pair = task_rendezvous::create{uint}(&app)!!; Sender stale = pair.sender; pair.sender.release()!!; pair.task.release()!!; (void)app.flush()!!;
    Pair replacement = task_rendezvous::create{uint}(&app)!!;
    check(@fault_is(stale.clone(), gpui::STALE_SENDER) && !replacement.sender.status()!!.delivered, "Sender generation cannot redirect reused cell/lease");
    task_rendezvous::Sender{ulong} wrong_sender = {replacement.sender.token};
    check(@fault_is(wrong_sender.status(), gpui::STALE_SENDER), "Sender result identity rejects before transport access");
    Task expired = tasks::ready{uint}(&app, 10)!!; Task expired_copy = expired; expired.release()!!;
    Task survivor = tasks::ready{uint}(&app, 11)!!;
    replacement.sender.deliver(&expired_copy)!!; (void)app.flush()!!;
    check(@fault_is(replacement.task.take_result(), gpui::STALE_TASK) && survivor.read_result()!! == 11, "Deferred stale task validation cannot release reused live lease"); survivor.release()!!;
    replacement.task.release()!!; replacement.sender.release()!!; (void)app.flush()!!;
    // Both external receiver leases are transferred away. Error cleanup may
    // release the currently finishing task; no slot or internal lease survives.
    left = task_rendezvous::create{uint}(&app)!!; right = task_rendezvous::create{uint}(&app)!!;
    left.sender.deliver(&right.task)!!; right.sender.deliver(&left.task)!!;
    left.sender.release()!!; right.sender.release()!!; (void)app.flush()!!; (void)app.flush()!!;
    check(!app.tasks.live_leases, "Ownerless relay cycle cleanup retires all internal leases");
    app.close()!!; other.close()!!;
}
fn void bounded_failures()
{
    gpui::App app; app.init()!!;
    Pair pair = task_rendezvous::create{uint}(&app)!!;
    Task child = future::spawn{uint,uint}(&app, 0, &dormant)!!;
    pair.sender.deliver(&child)!!;
    // Occupy dependency records with distinct valid targets. The relay's
    // ordinary poll failure must still release its owned child lease.
    Task target = future::spawn{uint,uint}(&app, 0, &dormant)!!;
    foreach (&waiter : app.tasks.waiters) *waiter = {target.waker()!!, target.waker()!!, true};
    (void)app.flush()!!;
    check(@fault_is(pair.task.take_result(), gpui::CAPACITY), "Full waiter table fails relay without leaking child ownership");
    target.release()!!; pair.task.release()!!; pair.sender.release()!!; app.cancel_tasks()!!;
    foreach (&cell : app.background.handoffs.cells) { check(!cell.occupied, "Failed relay cell retires"); cell.generation = ulong::max; }
    uint before = app.tasks.live_leases; uint effects = app.effect_count;
    check(@fault_is(task_rendezvous::create{uint}(&app), gpui::GENERATION_EXHAUSTED) && app.tasks.live_leases == before && app.effect_count == effects, "Exhausted cell generations reject before task publication");
    foreach (&cell : app.background.handoffs.cells) cell.generation = 0;
    foreach (&lease : app.background.handoffs.leases) lease.generation = ulong::max;
    check(@fault_is(task_rendezvous::create{uint}(&app), gpui::GENERATION_EXHAUSTED) && !app.tasks.live_leases && !app.effect_count, "Exhausted sender generations preserve registry and journal");
    app.close()!!;
}
fn void capacity_and_shutdown()
{
    gpui::App app; app.init()!!;
    Pair pair = task_rendezvous::create{uint}(&app)!!; Sender[127] clones;
    foreach (&entry : clones) *entry = pair.sender.clone()!!;
    uint before = app.tasks.live_leases; uint queued = app.effect_count;
    check(@fault_is(pair.sender.clone(), gpui::CAPACITY) && @fault_is(task_rendezvous::create{uint}(&app), gpui::CAPACITY) && app.tasks.live_leases == before && app.effect_count == queued, "Sender lease admission exhaustion preserves task journal");
    foreach (&entry : clones) entry.release()!!;
    pair.task.release()!!; pair.sender.release()!!; (void)app.flush()!!;
    Sender[64] senders;
    foreach (&entry : senders) { Pair next = task_rendezvous::create{uint}(&app)!!; *entry = next.sender.take(); next.task.release()!!; (void)app.flush()!!; }
    check(@fault_is(task_rendezvous::create{uint}(&app), gpui::CAPACITY) && !app.tasks.live_leases && !app.effect_count, "Cancelled receiver disposition cells remain bounded while senders own them");
    foreach (&entry : senders) entry.release()!!;
    pair = task_rendezvous::create{uint}(&app)!!; Task child = tasks::ready{uint}(&app, 5)!!;
    pair.sender.deliver(&child)!!; pair.sender.release()!!;
    app.shutdown_background()!!;
    check(pair.task.status()!!.phase == gpui::TaskPhase.CANCELLED && !app.background, "Engine shutdown cancels receiver and cleans transferred child before free");
    pair.task.release()!!; (void)app.flush()!!;
    pair = task_rendezvous::create{uint}(&app)!!; pair.task.release()!!;
    child = tasks::ready{uint}(&app, 6)!!; pair.sender.deliver(&child)!!; pair.sender.release()!!;
    app.cancel_tasks()!!;
    check(!app.tasks.live_leases, "Explicit task cancellation drains late delivered internal lease");
    app.close()!!;
}
fn void run()
{
    main_thread = platform::thread_id();
    basic(); pending_and_faults(); disposition(); threaded(); identity_and_cycles(); bounded_failures(); capacity_and_shutdown();
    io::printn("Task rendezvous V96 checks passed: real producer handoff, typed forwarding/wakes, cancel/detach/abandonment, cycles, owned results, bounded leases and shutdown");
}
