// Typed delayed task handoff. Producer methods use transport, never Task APIs.
module gpui::task_rendezvous <ResultType>;
import gpui @public, gpui::tasks @public, std::thread;
alias Task = tasks::Task{ResultType};
struct Sender { gpui::SenderToken token; }
struct Pair { Task task; Sender sender; }
fn gpui::TaskPoll? poll(void* value, gpui::PollToken token) @private
{
    gpui::HandoffReceiver* receiver = value; gpui::BackgroundEngine* engine = receiver.engine;
    gpui::TaskSlot* output = gpui::poll_slot(token, gpui::HandoffReceiver, ResultType)!;
    Task child;
    {
        engine.mx.lock()!!; defer engine.mx.unlock();
        gpui::HandoffCell* cell = gpui::handoff_cell(engine, receiver.id)!;
        if (!cell.child.app)
        {
            if (cell.phase == gpui::HandoffPhase.ABANDONED) return gpui::RENDEZVOUS_ABANDONED~;
            return gpui::TaskPoll.PENDING;
        }
        gpui::validate_handoff_chain(engine, cell.child, token.task)!;
        (void)gpui::task_slot(cell.child, ResultType)!;
        child = {cell.child};
    }
    gpui::TaskStatus status = child.status()!;
    if (status.phase == gpui::TaskPhase.PENDING || status.phase == gpui::TaskPhase.RUNNING)
    {
        (void)child.register_waker(token.task)!; return gpui::TaskPoll.PENDING;
    }
    ResultType result = child.take_result()!;
    engine.mx.lock()!!;
    gpui::HandoffCell* cell = gpui::handoff_cell(engine, receiver.id)!!;
    cell.child = {}; cell.phase = gpui::HandoffPhase.CONSUMED;
    engine.mx.unlock();
    *((ResultType*)output.output) = result; result = {}; output.has_output = true;
    child.release()!!; return gpui::TaskPoll.READY;
}
fn Pair? create(gpui::App* app)
{
    gpui::TaskAdmission admission = gpui::task_room(app)!;
    gpui::BackgroundEngine* engine = gpui::background_engine(app)!;
    engine.mx.lock()!!; defer engine.mx.unlock();
    if (engine.stopping) return gpui::BACKGROUND_STOPPING~;
    if (!engine.handoffs) engine.handoffs = mem::new(gpui::HandoffRegistry);
    uint index = gpui::LIMIT; bool exhausted = false;
    foreach (i, cell : engine.handoffs.cells)
    {
        if (cell.occupied) continue;
        if (cell.generation == ulong::max) { exhausted = true; continue; }
        index = (uint)i; break;
    }
    if (index == gpui::LIMIT) return exhausted ? gpui::GENERATION_EXHAUSTED~ : gpui::CAPACITY~;
    uint lease_index = 128; exhausted = false;
    foreach (i, lease : engine.handoffs.leases)
    {
        if (lease.active) continue;
        if (lease.generation == ulong::max) { exhausted = true; continue; }
        lease_index = (uint)i; break;
    }
    if (lease_index == 128) return exhausted ? gpui::GENERATION_EXHAUSTED~ : gpui::CAPACITY~;
    gpui::HandoffCell* cell = &engine.handoffs.cells[index]; ulong generation = cell.generation + 1;
    gpui::HandoffId id = {engine.identity,generation,index+1};
    gpui::HandoffReceiver* receiver = mem::new(gpui::HandoffReceiver); *receiver = {engine,id};
    ResultType* output = mem::new(ResultType);
    *cell = {.result_type=ResultType,.generation=generation,.owners=1,.phase=gpui::HandoffPhase.WAITING,.occupied=true,.receiving=true};
    gpui::TaskToken token = gpui::publish_task(app, admission, gpui::HandoffReceiver, ResultType,
        receiver, receiver, output, &gpui::drop_handoff_receiver, &tasks::drop_output{ResultType}, &poll);
    cell.receiver = gpui::task_waker(app, admission.slot);
    app.tasks.slots[admission.slot].abandon = &gpui::abandon_handoff;
    app.tasks.slots[admission.slot].handoff = id;
    gpui::SenderLease* lease = &engine.handoffs.leases[lease_index];
    lease.generation++; lease.slot = index; lease.active = true; engine.handoffs.live_leases++;
    return {{token},{{engine.directory_generation,lease.generation,engine.directory,lease_index+1}}};
}
fn Sender? Sender.clone(self) => {gpui::clone_sender(self.token, ResultType)!};
fn Sender Sender.take(&self) { Sender result = *self; *self = {}; return result; }
fn void? Sender.release(&self) { gpui::release_sender(&self.token, ResultType)!; }
fn gpui::SenderStatus? Sender.status(self) => gpui::sender_status(self.token, ResultType);
fn void? Sender.deliver(self, Task* source)
{
    if (!source) return gpui::INVALID_ENTITY_STATE~;
    gpui::deliver_sender(self.token, ResultType, &source.token)!;
}
