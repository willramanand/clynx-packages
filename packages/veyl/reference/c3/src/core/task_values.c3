module gpui::tasks <ResultType>;
import gpui @public;
struct Task { gpui::TaskToken token; }
struct ResultContext { gpui::TaskToken pin; gpui::ScopeToken scope; }
fn void drop_output(void* value) @private
{
    ResultType* output = value;
    $if $defined(ResultType.dispose): output.dispose(); $endif
    mem::free(value);
}
fn Task? ready_adopt(gpui::App* app, ResultType* source)
{
    if (!source) return gpui::INVALID_ENTITY_STATE~;
    gpui::TaskAdmission admission = gpui::task_room(app, source, false)!;
    ResultType* output = mem::new(ResultType); *output = *source; *source = {};
    return {gpui::publish_task(app, admission, ResultType, ResultType, null, null, output, null, &drop_output, null, true)};
}
macro Task? ready(gpui::App* app, ResultType value)
{
    $assert !$defined(ResultType.dispose) : "Disposable task results require explicit ready_adopt or typed operations";
    return ready_adopt(app, &value);
}
fn gpui::TaskStatus? Task.status(self)
{
    gpui::TaskSlot* slot = gpui::task_slot(self.token, ResultType)!; return {slot.phase, slot.error, slot.detached};
}
fn bool? Task.is_finished(self)
{
    gpui::TaskPhase phase = self.status()!.phase;
    return phase != gpui::TaskPhase.PENDING && phase != gpui::TaskPhase.RUNNING;
}
fn Task? Task.clone(self) => {gpui::clone_task(self.token, ResultType)!};
fn Task Task.take(&self) { Task result = *self; *self = {}; return result; }
fn void? Task.release(&self) { gpui::release_task(&self.token, ResultType)!; }
fn void? Task.detach(&self) { gpui::release_task(&self.token, ResultType, true)!; }
fn void? Task.cancel(self)
{
    (void)gpui::task_slot(self.token, ResultType)!;
    gpui::cancel_task(self.token.app, gpui::task_index(self.token));
}
fn gpui::Waker? Task.waker(self)
{
    (void)gpui::task_slot(self.token, ResultType)!;
    return gpui::task_waker(self.token.app, gpui::task_index(self.token));
}
fn bool? Task.register_waker(self, gpui::Waker target) => gpui::register_task_waiter(self.token, ResultType, target);
fn gpui::EntityId result_identity(gpui::TaskToken token) @private
{
    gpui::Waker waker = gpui::task_waker(token.app, gpui::task_index(token));
    return {(uptr)token.app, ResultType, token.app_identity, waker.generation, waker.slot};
}
fn ResultContext? begin_result(Task task) @private
{
    gpui::TaskSlot* slot = gpui::task_slot(task.token, ResultType)!;
    gpui::task_result_ready(slot)!;
    gpui::TaskToken pin = gpui::clone_task(task.token, ResultType, true)!;
    defer catch gpui::release_task(&pin, ResultType)!!;
    gpui::ScopeToken scope = gpui::begin_scope(pin.app, result_identity(pin), false)!;
    slot.readers++; return {pin, scope};
}
fn ResultType*? result_access(ResultContext context) @private
{
    gpui::ScopeRecord* scope = gpui::validate_scope(context.scope)!;
    gpui::TaskSlot* slot = gpui::task_slot(context.pin, ResultType)!;
    if (!scope.entity.equals(result_identity(context.pin))) return gpui::STALE_CONTEXT~;
    gpui::task_result_ready(slot)!;
    return slot.output;
}
fn void end_result(ResultContext* context) @private
{
    (void)result_access(*context)!!;
    gpui::TaskSlot* slot = gpui::task_slot(context.pin, ResultType)!!;
    slot.readers--; gpui::end_scope(context.scope);
    gpui::release_task(&context.pin, ResultType)!!; *context = {};
}
macro ResultType? ResultContext.read(self)
{
    $assert !$defined(ResultType.dispose) : "Disposable task results require explicit clone_owned or typed operations";
    return *result_access(self)!;
}
macro ResultType? ResultContext.clone_owned(self)
{
    $assert $defined(ResultType.clone) : "Task result cloning requires an explicit clone method";
    return result_access(self)!.clone();
}
macro void? Task.@read_result(self; @body(ResultContext context))
{
    ResultContext context = begin_result(self)!; defer end_result(&context);
    @body(context);
}
macro ResultType? Task.read_result(self)
{
    $assert !$defined(ResultType.dispose) : "Disposable task results require explicit clone_owned or typed operations";
    ResultContext context = begin_result(self)!; defer end_result(&context);
    return context.read();
}
macro ResultType? Task.clone_result(self)
{
    ResultContext context = begin_result(self)!; defer end_result(&context);
    return context.clone_owned();
}
macro bool? Task.try_read(self, ResultType* output)
{
    $assert !$defined(ResultType.dispose) : "Disposable task results require explicit clone_owned or typed operations";
    if (!output) return gpui::INVALID_ENTITY_STATE~;
    if (!self.is_finished()!) return false;
    ResultType value = self.read_result()!; *output = value; return true;
}
fn ResultType? Task.take_result(self) @nodiscard
{
    gpui::TaskSlot* slot = gpui::task_slot(self.token, ResultType)!;
    if (self.token.app.global_mutating) return gpui::GLOBAL_BUSY~;
    gpui::task_result_ready(slot)!;
    if (slot.readers) return gpui::BORROW_CONFLICT~;
    ResultType result = *((ResultType*)slot.output);
    *((ResultType*)slot.output) = {}; mem::free(slot.output); slot.output = null; slot.has_output = false; slot.phase = gpui::TaskPhase.TAKEN;
    return result;
}
// Pinned BackgroundExecutor::block_with_timeout (executor.rs:468-476). Drives
// the App-thread run loop until this task finishes, then takes its result.
// On TASK_TIMED_OUT the task stays pending and owned by the caller (pinned
// returns the unfinished future). Not callable from inside a poll or flush.
fn ResultType? Task.block_with_timeout(self, ulong timeout_ms) @nodiscard
{
    gpui::block_task(self.token, ResultType, timeout_ms)!;
    return self.take_result();
}
