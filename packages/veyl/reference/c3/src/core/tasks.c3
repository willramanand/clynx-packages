// Original C3 adaptation of pinned GPUI/scheduler foreground Task behavior.
// Explicit main-thread leases and poll callbacks; source map: docs/port-map.md.
module gpui;
import std::thread, std::time, std::time::clock;
excuse { STALE_TASK, STALE_POLL, TASK_PENDING, TASK_CANCELLED, RESULT_TAKEN,
    INVALID_POLL, RESULT_ALREADY_SET, TASK_ALIAS, TASK_SELF_WAIT, TASK_TIMED_OUT }
enum TaskPhase : uint { PENDING, RUNNING, READY, FAILED, CANCELLED, TAKEN }
enum TaskPoll : uint { PENDING, READY }
struct TaskStatus { TaskPhase phase; fault error; bool detached; }
struct Waker { App* app; ulong app_identity, generation; uint slot; }
struct TaskToken { App* app; ulong app_identity, generation; uint lease; }
struct PollToken { Waker task; ulong generation; }
alias TaskPollFn = fn TaskPoll?(void* state, PollToken context);
alias TaskAbandonFn = fn void(void* state, bool detached);
struct TaskSlot
{
    void* capture;
    void* state;
    void* output;
    typeid state_type, result_type;
    DropFn drop_state, drop_output;
    TaskPollFn poll;
    ulong generation, poll_generation;
    uint owners, readers;
    TaskPhase phase;
    fault error;
    bool occupied, queued, polling, detached, wake_requested, has_output;
    Deferred timer;
    TaskAbandonFn abandon;
    HandoffId handoff;
    // Foreground lane and optional window binding (async_context.c3).
    WindowRoute window;
    bool idle, window_bound;
}
struct TaskLease { ulong generation; uint slot; bool active; }
struct TaskWaiter { Waker source, target; bool active; }
const uint RETIRING_WINDOW_LIMIT @private = 8;
struct TaskRegistry
{
    TaskSlot[LIMIT] slots;
    TaskLease[256] leases;
    TaskWaiter[LIMIT] waiters;
    uint live_leases;
    // Windows whose bound tasks are being cancelled (dispose sees them closed).
    // Nested removal across registries stacks; past the cap every window
    // reports retiring (closed) until the overflowing retirement unwinds.
    WindowRoute[RETIRING_WINDOW_LIMIT] retiring;
    uint retiring_count, retiring_overflow;
}
struct TaskAdmission { uint slot, lease; }
fn bool Waker.equals(self, Waker other) => self.app == other.app && self.app_identity == other.app_identity && self.generation == other.generation && self.slot == other.slot;
fn Waker task_waker(App* app, uint index) @private => {app, app.identity, app.tasks.slots[index].generation, index + 1};
fn TaskSlot*? waker_slot(Waker waker) @private
{
    validate_app(waker.app)!;
    if (waker.app_identity != waker.app.identity || !waker.app.tasks || !waker.slot || waker.slot > LIMIT) return STALE_TASK~;
    TaskSlot* slot = &waker.app.tasks.slots[waker.slot - 1];
    if (!slot.occupied || !waker.generation || slot.generation != waker.generation) return STALE_TASK~;
    return slot;
}
fn TaskSlot*? task_slot_any(TaskToken token) @private
{
    validate_app(token.app)!;
    if (token.app_identity != token.app.identity || !token.app.tasks || !token.lease || token.lease > 256) return STALE_TASK~;
    TaskLease* lease = &token.app.tasks.leases[token.lease - 1];
    if (!lease.active || !token.generation || lease.generation != token.generation || lease.slot >= LIMIT) return STALE_TASK~;
    TaskSlot* slot = &token.app.tasks.slots[lease.slot];
    if (!slot.occupied) return STALE_TASK~;
    return slot;
}
fn TaskSlot*? task_slot(TaskToken token, typeid result_type) @private
{
    TaskSlot* slot = task_slot_any(token)!;
    if (slot.result_type != result_type) return STALE_TASK~;
    return slot;
}
fn uint task_index(TaskToken token) @private => token.app.tasks.leases[token.lease - 1].slot;
fn TaskAdmission? task_room(App* app, void* source = null, bool queued = true) @private
{
    validate_app(app)!;
    if (app.global_mutating) return GLOBAL_BUSY~;
    if (queued) { effect_room(app)!; if (app.pending_tasks_count >= LIMIT) return CAPACITY~; }
    if (!app.tasks) app.tasks = mem::new(TaskRegistry);
    foreach (slot : app.tasks.slots)
    {
        if (source && slot.occupied && (source == slot.state || source == slot.output)) return TASK_ALIAS~;
    }
    uint index = LIMIT; bool exhausted = false;
    foreach (i, slot : app.tasks.slots)
    {
        if (slot.occupied) continue;
        if (slot.generation == ulong::max) { exhausted = true; continue; }
        index = (uint)i; break;
    }
    if (index == LIMIT) return exhausted ? GENERATION_EXHAUSTED~ : CAPACITY~;
    exhausted = false;
    foreach (i, lease : app.tasks.leases)
    {
        if (lease.active) continue;
        if (lease.generation == ulong::max) { exhausted = true; continue; }
        return {index, (uint)i};
    }
    return exhausted ? GENERATION_EXHAUSTED~ : CAPACITY~;
}
fn TaskToken publish_task(App* app, TaskAdmission admission, typeid state_type, typeid result_type,
    void* capture, void* state, void* output, DropFn drop_state, DropFn drop_output, TaskPollFn poll, bool ready = false) @private
{
    volatile_dependency_reads(app);
    TaskSlot* slot = &app.tasks.slots[admission.slot]; ulong generation = slot.generation + 1;
    *slot = {.capture = capture, .state = state, .output = output, .state_type = state_type, .result_type = result_type,
        .drop_state = drop_state, .drop_output = drop_output, .poll = poll, .generation = generation, .owners = 1,
        .phase = ready ? TaskPhase.READY : TaskPhase.PENDING, .occupied = true, .queued = !ready, .has_output = ready};
    TaskLease* lease = &app.tasks.leases[admission.lease]; lease.generation++; lease.slot = admission.slot; lease.active = true;
    app.tasks.live_leases++;
    if (!ready) { app.pending_tasks_count++; append_effect(app, EffectKind.TASK, admission.slot); }
    return {app, app.identity, lease.generation, admission.lease + 1};
}
fn TaskToken? clone_task(TaskToken token, typeid result_type, bool internal = false) @private
{
    TaskSlot* slot = task_slot(token, result_type)!;
    if (token.app.global_mutating && !internal) return GLOBAL_BUSY~;
    foreach (index, &lease : token.app.tasks.leases)
    {
        if (lease.active || lease.generation == ulong::max) continue;
        lease.generation++; lease.slot = task_index(token); lease.active = true; slot.owners++; token.app.tasks.live_leases++;
        return {token.app, token.app.identity, lease.generation, (uint)index + 1};
    }
    return CAPACITY~;
}
fn void drop_task_input(App* app, TaskSlot* slot) @private
{
    if (!slot.capture) return;
    void* capture = slot.capture; DropFn drop = slot.drop_state;
    slot.capture = null; slot.state = null; slot.poll = null; slot.abandon = null; slot.handoff = {};
    bool previous = app.global_mutating; app.global_mutating = true; defer app.global_mutating = previous;
    drop(capture);
}
fn void drop_task_output(App* app, TaskSlot* slot) @private
{
    if (!slot.output) return;
    void* output = slot.output; bool owned = slot.has_output; DropFn drop = slot.drop_output;
    slot.output = null; slot.has_output = false;
    bool previous = app.global_mutating; app.global_mutating = true; defer app.global_mutating = previous;
    if (owned) { drop(output); }
    else { mem::free(output); }
}
fn void forget_task_waits(App* app, Waker task) @private
{
    foreach (&waiter : app.tasks.waiters) { if (waiter.active && waiter.target.equals(task)) waiter.active = false; }
}
fn void reclaim_task(App* app, uint index) @private
{
    TaskSlot* slot = &app.tasks.slots[index];
    if (slot.owners || slot.queued || slot.polling) return;
    if (slot.detached && (slot.phase == TaskPhase.PENDING || slot.phase == TaskPhase.RUNNING)) return;
    drop_task_input(app, slot); drop_task_output(app, slot);
    ulong generation = slot.generation; *slot = {.generation = generation};
}
fn bool? wake_task(Waker waker, bool internal = false) @private
{
    validate_app(waker.app)!;
    if (waker.app.global_mutating && !internal) return GLOBAL_BUSY~;
    if (catch invalid = waker_slot(waker)) return false;
    TaskSlot* slot = waker_slot(waker)!!;
    if (slot.phase != TaskPhase.PENDING && slot.phase != TaskPhase.RUNNING) return false;
    if (slot.queued) return true;
    effect_room(waker.app)!;
    if (slot.polling) { slot.wake_requested = true; return true; }
    if (waker.app.pending_tasks_count >= LIMIT) return CAPACITY~;
    slot.queued = true; waker.app.pending_tasks_count++; append_effect(waker.app, EffectKind.TASK, waker.slot - 1); return true;
}
fn bool? Waker.wake(self) => wake_task(self);
fn void? notify_task_waiters(App* app, Waker source) @private
{
    foreach (&waiter : app.tasks.waiters)
    {
        if (!waiter.active || !waiter.source.equals(source)) continue;
        (void)wake_task(waiter.target, true)!; waiter.active = false;
    }
}
fn void end_task(App* app, uint index) @private
{
    TaskSlot* slot = &app.tasks.slots[index];
    slot.timer.cancel()!!;
    Waker id = task_waker(app, index); forget_task_waits(app, id);
    drop_task_input(app, slot);
    if (slot.phase != TaskPhase.READY) drop_task_output(app, slot);
    notify_task_waiters(app, id)!!;
    reclaim_task(app, index);
}
fn void cancel_task(App* app, uint index) @private
{
    TaskSlot* slot = &app.tasks.slots[index];
    if (slot.phase != TaskPhase.PENDING && slot.phase != TaskPhase.RUNNING) return;
    slot.phase = TaskPhase.CANCELLED;
    if (!slot.polling) end_task(app, index);
}
fn void? release_task(TaskToken* token, typeid result_type, bool detach = false) @private
{
    TaskSlot* slot = task_slot(*token, result_type)!; App* app = token.app; uint index = task_index(*token);
    if (detach) slot.detached = true;
    app.tasks.leases[token.lease - 1].active = false; app.tasks.live_leases--; slot.owners--; *token = {};
    bool abandoned = !slot.owners && slot.abandon;
    if (abandoned)
    {
        TaskAbandonFn callback = slot.abandon; slot.abandon = null;
        bool previous = app.global_mutating; app.global_mutating = true;
        callback(slot.capture, slot.detached); app.global_mutating = previous;
    }
    if (!slot.owners && (!slot.detached || abandoned)) cancel_task(app, index);
    reclaim_task(app, index);
}
fn TaskSlot*? poll_slot(PollToken token, typeid state_type, typeid result_type) @private
{
    TaskSlot* slot = waker_slot(token.task)!;
    if (!slot.polling || !slot.capture || slot.poll_generation != token.generation || slot.state_type != state_type || slot.result_type != result_type) return STALE_POLL~;
    return slot;
}
fn void? task_result_ready(TaskSlot* slot) @private
{
    switch (slot.phase)
    {
        case READY: if (!slot.has_output || !slot.output) return INVALID_POLL~;
        case FAILED: return slot.error~;
        case CANCELLED: return TASK_CANCELLED~;
        case TAKEN: return RESULT_TAKEN~;
        default: return TASK_PENDING~;
    }
}
fn uint run_task(App* app, uint index) @private
{
    TaskSlot* slot = &app.tasks.slots[index]; slot.queued = false;
    if (slot.phase == TaskPhase.CANCELLED) { reclaim_task(app, index); return 0; }
    if (slot.poll_generation == ulong::max)
    {
        slot.phase = TaskPhase.FAILED; slot.error = GENERATION_EXHAUSTED; end_task(app, index); return 0;
    }
    slot.poll_generation++; slot.polling = true; slot.phase = TaskPhase.RUNNING; slot.wake_requested = false;
    TaskPoll? polled = slot.poll(slot.capture, {task_waker(app, index), slot.poll_generation});
    fault error; TaskPoll result;
    if (catch err = polled) { error = err; }
    else { result = polled; }
    slot.polling = false;
    if (slot.phase != TaskPhase.CANCELLED)
    {
        if (!error && ((result != TaskPoll.PENDING && result != TaskPoll.READY) || (slot.has_output != (result == TaskPoll.READY)))) error = INVALID_POLL;
        if (error) { slot.phase = TaskPhase.FAILED; slot.error = error; }
        else { slot.phase = result == TaskPoll.READY ? TaskPhase.READY : TaskPhase.PENDING; }
    }
    if (slot.phase != TaskPhase.PENDING) { end_task(app, index); }
    else if (slot.wake_requested) { (void)wake_task(task_waker(app, index), true)!!; }
    return 1;
}
fn bool? register_task_waiter(TaskToken source, typeid result_type, Waker target) @private
{
    TaskSlot* slot = task_slot(source, result_type)!;
    if (target.app != source.app || target.app_identity != source.app_identity) return WRONG_APP~;
    if (source.app.global_mutating) return GLOBAL_BUSY~;
    if (catch invalid = waker_slot(target)) return false;
    TaskSlot* recipient = waker_slot(target)!!;
    if (recipient.phase != TaskPhase.PENDING && recipient.phase != TaskPhase.RUNNING) return false;
    Waker id = task_waker(source.app, task_index(source));
    if (id.equals(target)) return TASK_SELF_WAIT~;
    if (slot.phase != TaskPhase.PENDING && slot.phase != TaskPhase.RUNNING) return wake_task(target);
    foreach (waiter : source.app.tasks.waiters)
    {
        if (waiter.active && waiter.source.equals(id) && waiter.target.equals(target)) return true;
    }
    foreach (&waiter : source.app.tasks.waiters)
    {
        if (!waiter.active) { *waiter = {id, target, true}; return true; }
    }
    return CAPACITY~;
}
fn void? App.cancel_tasks(&self)
{
    validate_app(self)!;
    if (self.global_mutating) return GLOBAL_BUSY~;
    if (self.flushing) return REENTRANT_FLUSH~;
    if (self.active_scopes) return BORROW_CONFLICT~;
    validate_effects(self)!;
    if (!self.tasks) return;
    uint remaining = 0;
    foreach (effect : self.effects[:self.effect_count])
    {
        if (effect.kind == EffectKind.TASK) { self.tasks.slots[effect.index].queued = false; }
        else { self.effects[remaining++] = effect; }
    }
    self.effect_count = remaining; self.pending_tasks_count = 0;
    for (uint i = 0; i < LIMIT; i++)
    {
        if (!self.tasks.slots[i].occupied) continue;
        cancel_task(self, i); reclaim_task(self, i);
    }
    // Dependency cancellation can signal tasks later in the same registry pass.
    remaining = 0;
    foreach (effect : self.effects[:self.effect_count])
    {
        if (effect.kind == EffectKind.TASK) { self.tasks.slots[effect.index].queued = false; }
        else { self.effects[remaining++] = effect; }
    }
    self.effect_count = remaining; self.pending_tasks_count = 0;
    for (uint i = 0; i < LIMIT; i++) { if (self.tasks.slots[i].occupied) reclaim_task(self, i); }
    if (self.background) collect_handoff_deliveries(self.background);
}
// Foreground lanes. Pinned ForegroundExecutor::spawn_with_priority ignores
// priority (executor.rs:385-396); only spawn_when_idle reaches the Windows
// main-thread queue at Priority::Low (platform.rs:1505-1513, Windows dispatcher
// keeps that default). C3 keeps every other effect of a flush batch in FIFO
// order and moves idle task polls after the batch's other effects (stable
// partition): deterministic, no weighted coin flip.
fn void order_task_effects(App* app, Effect[] batch) @private
{
    if (!app.tasks) return;
    Effect[LIMIT] idle; uint idle_count, kept;
    foreach (effect : batch)
    {
        if (effect.kind == EffectKind.TASK && effect.index < LIMIT && app.tasks.slots[effect.index].idle)
        {
            if (idle_count == LIMIT) return;
            idle[idle_count++] = effect;
        }
    }
    if (!idle_count) return;
    foreach (effect : batch)
    {
        if (effect.kind == EffectKind.TASK && effect.index < LIMIT && app.tasks.slots[effect.index].idle) continue;
        batch[kept++] = effect;
    }
    foreach (effect : idle[:idle_count]) batch[kept++] = effect;
}
fn void? configure_task(TaskToken token, typeid result_type, bool idle, WindowRoute* window = null) @private
{
    TaskSlot* slot = task_slot(token, result_type)!;
    slot.idle = idle;
    if (window) { slot.window = *window; slot.window_bound = true; }
}
// Window-bound foreground tasks end with their window: no poll runs after the
// retained window record is retired. A poll in progress finishes, then ends.
fn void retire_window_tasks(App* app, WindowRoute route) @private
{
    if (!app.tasks) return;
    TaskRegistry* tasks = app.tasks;
    if (tasks.retiring_count == RETIRING_WINDOW_LIMIT)
    {
        tasks.retiring_overflow++;
    }
    else
    {
        tasks.retiring[tasks.retiring_count++] = route;
    }
    defer
    {
        if (tasks.retiring_overflow) { tasks.retiring_overflow--; } else { tasks.retiring_count--; }
    }
    for (uint i = 0; i < LIMIT; i++)
    {
        TaskSlot* slot = &app.tasks.slots[i];
        if (!slot.occupied || !slot.window_bound || !same_window_route(slot.window, route)) continue;
        slot.window_bound = false; slot.window = {};
        cancel_task(app, i); reclaim_task(app, i);
    }
}
fn bool window_tasks_retiring(App* app, WindowRoute route) @private
{
    if (!app.tasks) return false;
    if (app.tasks.retiring_overflow) return true;
    foreach (retiring : app.tasks.retiring[:app.tasks.retiring_count])
    {
        if (same_window_route(retiring, route)) return true;
    }
    return false;
}
// BackgroundExecutor::block_with_timeout (executor.rs:468-476) adapted to the
// App-thread run loop: flush, then wait on background completions or timers.
// Native monotonic deadline, independent of the injected timer clock, as in
// App.shutdown. Timeout leaves the task pending and still owned by the caller.
// At least one flush runs before the deadline is checked, so timeout 0 still
// finishes ready work. Each flush delivers all pending effects: an unrelated
// observer error ends the block with that error. No native message pumping:
// work that needs the Win32 message loop does not progress while blocked.
fn void? block_task(TaskToken token, typeid result_type, ulong timeout_ms) @private
{
    App* app = token.app;
    TaskSlot* slot = task_slot(token, result_type)!;
    if (app.flushing) return REENTRANT_FLUSH~;
    time::Clock started = clock::now();
    while (true)
    {
        slot = task_slot(token, result_type)!;
        if (slot.phase != TaskPhase.PENDING && slot.phase != TaskPhase.RUNNING) return;
        (void)app.flush()!;
        slot = task_slot(token, result_type)!;
        if (slot.phase != TaskPhase.PENDING && slot.phase != TaskPhase.RUNNING) return;
        ulong elapsed = (ulong)started.to_now() / 1_000_000;
        if (elapsed >= timeout_ms) return TASK_TIMED_OUT~;
        if (app.effect_count) continue;
        ulong remaining = timeout_ms - elapsed;
        uint wait = app.timer_wait()!;
        if ((ulong)wait > remaining) wait = (uint)remaining;
        if (!wait) continue;
        if (app.background) { (void)app.wait_background(wait)!; }
        else { thread::sleep_ms(wait)!; }
    }
}
