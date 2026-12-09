// Typed manually polled C3 futures. Source behavior mapping: docs/port-map.md.
module gpui::future <StateType, ResultType>;
import gpui @public, gpui::tasks @public;
alias Task = tasks::Task{ResultType};
struct Context { gpui::PollToken token; }
alias PollFn = fn gpui::TaskPoll?(Context context);
struct Capture { StateType state; PollFn poll; }
fn void dispose_capture(void* value) @private
{
    Capture* capture = value;
    $if $defined(StateType.dispose): capture.state.dispose(); $endif
    mem::free(capture);
}
fn gpui::TaskPoll? poll_capture(void* value, gpui::PollToken token) @private
{
    Capture* capture = value; return capture.poll({token});
}
fn Task? adopt(gpui::App* app, StateType* source, PollFn poll, bool idle = false)
{
    if (!poll) return gpui::INVALID_CALLBACK~;
    if (!source) return gpui::INVALID_ENTITY_STATE~;
    gpui::TaskAdmission admission = gpui::task_room(app, source)!;
    Capture* capture = mem::new(Capture); ResultType* output = mem::new(ResultType);
    capture.state = *source; capture.poll = poll; *source = {};
    Task task = {gpui::publish_task(app, admission, StateType, ResultType, capture, &capture.state, output,
        &dispose_capture, &tasks::drop_output{ResultType}, &poll_capture)};
    gpui::configure_task(task.token, ResultType, idle)!!;
    return task;
}
// Origins: App*, AsyncApp (pinned AsyncApp::spawn) or any scoped context with app().
macro Task? spawn(origin, StateType state, PollFn poll)
{
    $assert !$defined(StateType.dispose) : "Disposable future state requires explicit adopt or typed operations";
    gpui::App* app = gpui::context_origin_app(origin)!;
    return adopt(app, &state, poll);
}
// Pinned App::spawn_with_priority (app.rs:2463). Foreground priority is accepted
// and ignored, as in pinned ForegroundExecutor::spawn_with_priority
// (executor.rs:385-396): main-thread polls stay FIFO.
macro Task? spawn_with_priority(origin, gpui::Priority priority, StateType state, PollFn poll)
{
    $assert !$defined(StateType.dispose) : "Disposable future state requires explicit adopt or typed operations";
    gpui::App* app = gpui::context_origin_app(origin)!;
    gpui::validate_background_priority(priority)!;
    return adopt(app, &state, poll);
}
// Pinned ForegroundExecutor::spawn_when_idle (executor.rs:409). Windows keeps
// the default dispatch at Priority::Low and ignores timeout_ms; polls run after
// the flush batch's other task polls. Bound slices with App.idle_time_remaining.
fn Task? adopt_when_idle(gpui::App* app, StateType* source, PollFn poll, ulong timeout_ms = 0) => adopt(app, source, poll, true);
macro Task? spawn_when_idle(origin, StateType state, PollFn poll, ulong timeout_ms = 0)
{
    $assert !$defined(StateType.dispose) : "Disposable future state requires explicit adopt_when_idle or typed operations";
    gpui::App* app = gpui::context_origin_app(origin)!;
    return adopt(app, &state, poll, true);
}
fn gpui::TaskSlot*? access(Context context) @private => gpui::poll_slot(context.token, StateType, ResultType);
fn gpui::App*? Context.app(self) { (void)access(self)!; return self.token.task.app; }
fn gpui::Waker? Context.waker(self) { (void)access(self)!; return self.token.task; }
// Pinned spawn passes &mut AsyncApp; C3 polls derive the checked weak handle.
fn gpui::AsyncApp? Context.to_async(self) => self.app()!.to_async();
fn bool? Context.cancelled(self) => access(self)!.phase == gpui::TaskPhase.CANCELLED;
macro StateType? Context.read(self)
{
    $assert !$defined(StateType.dispose) : "Disposable future state requires explicit clone_owned or typed operations";
    return *((StateType*)access(self)!.state);
}
macro void? Context.set(self, StateType state)
{
    $assert !$defined(StateType.dispose) : "Disposable future state requires explicit adopt_state or typed operations";
    gpui::TaskSlot* slot = access(self)!;
    if (self.token.task.app.global_mutating) return gpui::GLOBAL_BUSY~;
    *((StateType*)slot.state) = state;
}
macro StateType? Context.clone_owned(self)
{
    $assert $defined(StateType.clone) : "Future state cloning requires an explicit clone method";
    return ((StateType*)access(self)!.state).clone();
}
fn StateType? Context.take_state(self) @nodiscard
{
    gpui::TaskSlot* slot = access(self)!;
    if (self.token.task.app.global_mutating) return gpui::GLOBAL_BUSY~;
    StateType* state = slot.state; StateType result = *state; *state = {}; return result;
}
fn void? Context.adopt_state(self, StateType* source)
{
    gpui::TaskSlot* slot = access(self)!; gpui::App* app = self.token.task.app;
    if (app.global_mutating) return gpui::GLOBAL_BUSY~;
    if (!source) return gpui::INVALID_ENTITY_STATE~;
    if (source == slot.state || source == slot.output) return gpui::TASK_ALIAS~;
    StateType old = *((StateType*)slot.state); *((StateType*)slot.state) = *source; *source = {};
    $if $defined(StateType.dispose):
        bool previous = app.global_mutating; app.global_mutating = true; defer app.global_mutating = previous; old.dispose();
    $endif
}
fn void? Context.complete_adopt(self, ResultType* source)
{
    gpui::TaskSlot* slot = access(self)!;
    if (self.token.task.app.global_mutating) return gpui::GLOBAL_BUSY~;
    if (!source) return gpui::INVALID_ENTITY_STATE~;
    if (slot.has_output) return gpui::RESULT_ALREADY_SET~;
    if (source == slot.state || source == slot.output) return gpui::TASK_ALIAS~;
    *((ResultType*)slot.output) = *source; *source = {}; slot.has_output = true;
}
macro void? Context.complete(self, ResultType value)
{
    $assert !$defined(ResultType.dispose) : "Disposable task results require explicit complete_adopt or typed operations";
    self.complete_adopt(&value)!;
}
fn void? Context.sleep_until(self, ulong deadline_ms)
{
    (void)access(self)!; gpui::task_sleep(self.token, deadline_ms, false)!;
}
fn void? Context.sleep_for(self, ulong delay_ms)
{
    (void)access(self)!; gpui::task_sleep(self.token, delay_ms, true)!;
}
