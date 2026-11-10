// CPU data is explicitly transferred. C3 does not prove Send or inspect nested
// pointers; callers must not share app/entity state or unsynchronized data.
module gpui::background <InputType, ResultType>;
import gpui @public, gpui::tasks @public;
import std::thread;
alias Task = tasks::Task{ResultType};
struct Context { gpui::BackgroundToken token; }
alias RunFn = fn void?(Context context);
alias PollFn = fn gpui::TaskPoll?(Context context);
struct Capture { InputType input; RunFn run; PollFn poll; }
fn void drop_input(void* value) @private
{
    Capture* capture = value;
    $if $defined(InputType.dispose): capture.input.dispose(); $endif
    mem::free(capture);
}
fn void? run_capture(void* value, gpui::BackgroundToken token) @private
{
    Capture* capture = value; capture.run({token})!;
}
fn gpui::TaskPoll? poll_capture(void* value, gpui::BackgroundToken token) @private
{
    Capture* capture = value; return capture.poll({token});
}
fn gpui::BackgroundJob*? access(Context context) @private => gpui::background_access(context.token, InputType, ResultType);
fn gpui::TaskPoll? poll_result(void* value, gpui::PollToken token) @private
{
    gpui::BackgroundJob* job = value;
    gpui::TaskSlot* slot = gpui::poll_slot(token, InputType, ResultType)!;
    job.engine.mx.lock()!!; defer job.engine.mx.unlock();
    if (!job.done) return gpui::TaskPoll.PENDING;
    if (job.error) return job.error~;
    if (!job.has_output) return gpui::BACKGROUND_NO_RESULT~;
    *((ResultType*)slot.output) = *((ResultType*)job.output);
    *((ResultType*)job.output) = {}; job.has_output = false; slot.has_output = true;
    return gpui::TaskPoll.READY;
}
fn Task? adopt_job(gpui::App* app, InputType* source, RunFn run, PollFn poll, gpui::BackgroundPriority priority,
    gpui::DedicatedState* session = null) @private
{
    gpui::validate_background_priority(priority)!;
    if (!source) return gpui::INVALID_ENTITY_STATE~;
    if (!run && !poll) return gpui::INVALID_CALLBACK~;
    gpui::TaskAdmission admission = gpui::task_room(app, source)!;
    gpui::BackgroundEngine* engine = gpui::background_engine(app)!;
    engine.mx.lock()!!; defer engine.mx.unlock();
    if (engine.stopping) return gpui::BACKGROUND_STOPPING~;
    if (session)
    {
        if (session.engine != engine) return gpui::WRONG_APP~;
        if (session.stopping || session.joined) return gpui::DEDICATED_CLOSED~;
    }
    uint index = gpui::LIMIT;
    foreach (i, job : engine.jobs)
    {
        if (job && (source == job.input || source == job.output)) return gpui::TASK_ALIAS~;
        if (!job && index == gpui::LIMIT && engine.generations[i] != ulong::max) index = (uint)i;
    }
    if (index == gpui::LIMIT) return gpui::CAPACITY~;
    if (!session) gpui::prepare_background_pool(engine)!;
    Capture* capture = mem::new(Capture); defer catch mem::free(capture);
    ResultType* output = mem::new(ResultType); defer catch mem::free(output);
    ResultType* delivered = mem::new(ResultType); defer catch mem::free(delivered);
    gpui::BackgroundJob* job = mem::new(gpui::BackgroundJob); defer catch mem::free(job);
    capture.input = *source; capture.run = run; capture.poll = poll;
    *job = {.engine = engine, .session = session, .capture = capture, .input = &capture.input, .output = output,
        .drop_input = &drop_input, .drop_output = &tasks::drop_output{ResultType},
        .run = run ? &run_capture : null, .poll = poll ? &poll_capture : null,
        .input_type = InputType, .result_type = ResultType, .slot = index,
        .generation = engine.generations[index] + 1, .receiver = true, .priority = priority};
    // The worker's first operation locks mx. Publish the task and consume the
    // source only after the pool has accepted it; failed spawn keeps ownership.
    gpui::enqueue_background(job)!;
    gpui::TaskToken token = gpui::publish_task(app, admission, InputType, ResultType, job, job, delivered,
        &gpui::release_background, &tasks::drop_output{ResultType}, &poll_result);
    job.target = gpui::task_waker(app, admission.slot);
    engine.generations[index] = job.generation; engine.jobs[index] = job; *source = {};
    if (session) session.jobs++;
    return {token};
}
fn Task? adopt(gpui::App* app, InputType* source, RunFn run, gpui::BackgroundPriority priority = gpui::BackgroundPriority.MEDIUM) => adopt_job(app, source, run, null, priority);
fn Task? adopt_future(gpui::App* app, InputType* source, PollFn poll, gpui::BackgroundPriority priority = gpui::BackgroundPriority.MEDIUM) => adopt_job(app, source, null, poll, priority);
fn Task? adopt_on(gpui::Dedicated dedicated, InputType* source, RunFn run)
{
    gpui::DedicatedState* session = gpui::dedicated_slot(dedicated)!;
    return adopt_job(dedicated.app, source, run, null, gpui::BackgroundPriority.MEDIUM, session);
}
fn Task? adopt_future_on(gpui::Dedicated dedicated, InputType* source, PollFn poll)
{
    gpui::DedicatedState* session = gpui::dedicated_slot(dedicated)!;
    return adopt_job(dedicated.app, source, null, poll, gpui::BackgroundPriority.MEDIUM, session);
}
macro Task? spawn_on(gpui::Dedicated dedicated, InputType value, RunFn run)
{
    $assert !$defined(InputType.dispose) : "Disposable background input requires explicit adopt or typed operations";
    return adopt_on(dedicated, &value, run);
}
macro Task? spawn_future_on(gpui::Dedicated dedicated, InputType value, PollFn poll)
{
    $assert !$defined(InputType.dispose) : "Disposable background input requires explicit adopt or typed operations";
    return adopt_future_on(dedicated, &value, poll);
}
macro Task? spawn_future(gpui::App* app, InputType value, PollFn poll, gpui::BackgroundPriority priority = gpui::BackgroundPriority.MEDIUM)
{
    $assert !$defined(InputType.dispose) : "Disposable background input requires explicit adopt or typed operations";
    return adopt_future(app, &value, poll, priority);
}
macro Task? spawn(gpui::App* app, InputType value, RunFn run, gpui::BackgroundPriority priority = gpui::BackgroundPriority.MEDIUM)
{
    $assert !$defined(InputType.dispose) : "Disposable background input requires explicit adopt or typed operations";
    return adopt(app, &value, run, priority);
}
macro InputType? Context.read(self)
{
    $assert !$defined(InputType.dispose) : "Disposable background input requires explicit clone_owned or typed operations";
    return *((InputType*)access(self)!.input);
}
macro InputType? Context.clone_owned(self)
{
    $assert $defined(InputType.clone) : "Background input cloning requires an explicit clone method";
    gpui::BackgroundJob* job = access(self)!;
    if (job.input_busy) return gpui::BORROW_CONFLICT~;
    job.input_busy = true; defer job.input_busy = false;
    return ((InputType*)job.input).clone();
}
fn InputType? Context.take_input(self) @nodiscard
{
    gpui::BackgroundJob* job = access(self)!;
    if (job.input_busy) return gpui::BORROW_CONFLICT~;
    InputType* input = job.input; InputType result = *input; *input = {}; return result;
}
fn bool? Context.cancelled(self)
{
    gpui::BackgroundJob* job = access(self)!;
    job.engine.mx.lock()!!; defer job.engine.mx.unlock(); return job.cancelled;
}
fn gpui::BackgroundWaker? Context.waker(self)
{
    gpui::BackgroundJob* job = access(self)!;
    if (!job.poll) return gpui::INVALID_POLL~;
    return gpui::background_waker(job);
}
fn gpui::BackgroundPriority? Context.priority(self) => access(self)!.priority;
fn bool? Context.dedicated(self) => access(self)!.session != null;
fn ulong? Context.now(self)
{
    gpui::BackgroundJob* job = access(self)!;
    job.engine.mx.lock()!!; defer job.engine.mx.unlock();
    ulong now = gpui::background_time(job.engine)!;
    job.engine.timer_last = now; job.engine.timer_clock_started = true; return now;
}
fn void? Context.sleep_until(self, ulong deadline_ms) { gpui::background_sleep(access(self)!, deadline_ms, false)!; }
fn void? Context.sleep_for(self, ulong delay_ms) { gpui::background_sleep(access(self)!, delay_ms, true)!; }
fn gpui::BackgroundSleepStatus? Context.sleep_status(self)
{
    gpui::BackgroundJob* job = access(self)!;
    job.engine.mx.lock()!!; defer job.engine.mx.unlock(); return {job.timer_waiting, job.timer_deadline};
}
fn bool? Context.cancel_sleep(self)
{
    gpui::BackgroundJob* job = access(self)!;
    if (job.input_busy) return gpui::BORROW_CONFLICT~;
    job.engine.mx.lock()!!; defer job.engine.mx.unlock();
    bool waiting = job.timer_waiting; gpui::background_timer_clear(job); return waiting;
}
macro void? Context.set(self, InputType value)
{
    $assert !$defined(InputType.dispose) : "Disposable background input requires explicit adopt_input or typed operations";
    gpui::BackgroundJob* job = access(self)!;
    if (job.input_busy) return gpui::BORROW_CONFLICT~;
    *((InputType*)job.input) = value;
}
fn void? Context.adopt_input(self, InputType* source)
{
    gpui::BackgroundJob* job = access(self)!;
    if (job.input_busy) return gpui::BORROW_CONFLICT~;
    if (!source) return gpui::INVALID_ENTITY_STATE~;
    if (source == job.input || source == job.output) return gpui::TASK_ALIAS~;
    InputType old = *((InputType*)job.input); *((InputType*)job.input) = *source; *source = {};
    $if $defined(InputType.dispose):
        job.input_busy = true; defer job.input_busy = false; old.dispose();
    $endif
}
fn void? Context.complete_adopt(self, ResultType* source)
{
    gpui::BackgroundJob* job = access(self)!;
    if (job.input_busy) return gpui::BORROW_CONFLICT~;
    if (!source) return gpui::INVALID_ENTITY_STATE~;
    if (job.has_output) return gpui::RESULT_ALREADY_SET~;
    if (source == job.input || source == job.output) return gpui::TASK_ALIAS~;
    *((ResultType*)job.output) = *source; *source = {}; job.has_output = true;
}
macro void? Context.complete(self, ResultType value)
{
    $assert !$defined(ResultType.dispose) : "Disposable background results require explicit complete_adopt or typed operations";
    self.complete_adopt(&value)!;
}
