// CPU data is explicitly transferred. C3 does not prove Send or inspect nested
// pointers; callers must not share app/entity state or unsynchronized data.
module gpui::background <InputType, ResultType>;
import gpui @public, gpui::tasks @public;
import std::thread;
alias Task = tasks::Task{ResultType};
struct Context { gpui::BackgroundToken token; }
alias RunFn = fn void?(Context context);
struct Capture { InputType input; RunFn run; }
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
fn Task? adopt(gpui::App* app, InputType* source, RunFn run)
{
    if (!source) return gpui::INVALID_ENTITY_STATE~;
    if (!run) return gpui::INVALID_CALLBACK~;
    gpui::TaskAdmission admission = gpui::task_room(app, source)!;
    gpui::BackgroundEngine* engine = gpui::background_engine(app)!;
    engine.mx.lock()!!; defer engine.mx.unlock();
    if (engine.stopping) return gpui::BACKGROUND_STOPPING~;
    uint index = gpui::LIMIT;
    foreach (i, job : engine.jobs)
    {
        if (job && (source == job.input || source == job.output)) return gpui::TASK_ALIAS~;
        if (!job && index == gpui::LIMIT && engine.generations[i] != ulong::max) index = (uint)i;
    }
    if (index == gpui::LIMIT) return gpui::CAPACITY~;
    Capture* capture = mem::new(Capture); defer catch mem::free(capture);
    ResultType* output = mem::new(ResultType); defer catch mem::free(output);
    ResultType* delivered = mem::new(ResultType); defer catch mem::free(delivered);
    gpui::BackgroundJob* job = mem::new(gpui::BackgroundJob); defer catch mem::free(job);
    capture.input = *source; capture.run = run;
    *job = {.engine = engine, .capture = capture, .input = &capture.input, .output = output,
        .drop_input = &drop_input, .drop_output = &tasks::drop_output{ResultType}, .run = &run_capture,
        .input_type = InputType, .result_type = ResultType, .slot = index,
        .generation = engine.generations[index] + 1, .receiver = true};
    // The worker's first operation locks mx. Publish the task and consume the
    // source only after the pool has accepted it; failed spawn keeps ownership.
    engine.pool.try_add_task(&gpui::background_worker, job)!;
    gpui::TaskToken token = gpui::publish_task(app, admission, InputType, ResultType, job, job, delivered,
        &gpui::release_background, &tasks::drop_output{ResultType}, &poll_result);
    job.target = gpui::task_waker(app, admission.slot);
    engine.generations[index] = job.generation; engine.jobs[index] = job; *source = {};
    return {token};
}
macro Task? spawn(gpui::App* app, InputType value, RunFn run)
{
    $assert !$defined(InputType.dispose) : "Disposable background input requires explicit adopt or typed operations";
    return adopt(app, &value, run);
}
macro InputType? Context.read(self)
{
    $assert !$defined(InputType.dispose) : "Disposable background input requires explicit clone_owned or typed operations";
    return *((InputType*)access(self)!.input);
}
macro InputType? Context.clone_owned(self)
{
    $assert $defined(InputType.clone) : "Background input cloning requires an explicit clone method";
    return ((InputType*)access(self)!.input).clone();
}
fn InputType? Context.take_input(self) @nodiscard
{
    InputType* input = access(self)!.input; InputType result = *input; *input = {}; return result;
}
fn bool? Context.cancelled(self)
{
    gpui::BackgroundJob* job = access(self)!;
    job.engine.mx.lock()!!; defer job.engine.mx.unlock(); return job.cancelled;
}
fn void? Context.complete_adopt(self, ResultType* source)
{
    gpui::BackgroundJob* job = access(self)!;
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
