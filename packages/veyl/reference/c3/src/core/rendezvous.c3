// Original C3 adaptation of pinned scheduler Task::rendezvous disposition.
// Transport is synchronized; app-owned Task leases/results remain main-thread.
module gpui;
import std::thread;
excuse { STALE_SENDER, ALREADY_DELIVERED, RENDEZVOUS_ABANDONED, RENDEZVOUS_CYCLE, INVALID_HANDOFF }
enum HandoffPhase : uint { WAITING, DELIVERED, CONSUMED, CANCELLED, DETACHED, ABANDONED }
struct SenderStatus { HandoffPhase phase; uint owners; bool delivered; }
struct SenderToken { ulong engine, generation; uint directory, lease; }
struct HandoffId { ulong engine, generation; uint slot; }
struct HandoffCell @private
{
    typeid result_type;
    Waker receiver;
    TaskToken child;
    ulong generation;
    uint owners;
    HandoffPhase phase;
    bool occupied, receiving, delivered, notify;
}
struct SenderLease @private { ulong generation; uint slot; bool active; }
struct HandoffRegistry @private { HandoffCell[LIMIT] cells; SenderLease[128] leases; uint live_leases; }
struct HandoffReceiver @private { BackgroundEngine* engine; HandoffId id; }
struct SenderAccess @private { BackgroundEngine* engine; HandoffCell* cell; SenderLease* lease; }
fn HandoffCell*? handoff_cell(BackgroundEngine* engine, HandoffId id) @private
{
    if (!engine.handoffs || id.engine != engine.identity || !id.slot || id.slot > LIMIT || !id.generation) return INVALID_HANDOFF~;
    HandoffCell* cell = &engine.handoffs.cells[id.slot - 1];
    if (!cell.occupied || cell.generation != id.generation) return INVALID_HANDOFF~;
    return cell;
}
fn void reclaim_handoff(HandoffCell* cell) @private
{
    if (cell.owners || cell.receiving || cell.child.app) return;
    ulong generation = cell.generation; *cell = {.generation=generation};
}
fn SenderAccess? lock_sender(SenderToken token, typeid result_type) @private
{
    if (!token.directory || token.directory > LIMIT || !token.engine || !token.lease || token.lease > 128 || !token.generation) return STALE_SENDER~;
    background_directory_once.call(&init_background_directory);
    if (background_directory.error) return background_directory.error~;
    background_directory.mx.lock()!!; defer catch background_directory.mx.unlock();
    BackgroundEntry* entry = &background_directory.entries[token.directory - 1];
    if (!entry.engine || entry.generation != token.engine) return STALE_SENDER~;
    BackgroundEngine* engine = entry.engine;
    engine.mx.lock()!!; defer catch engine.mx.unlock();
    if (engine.stopping || !engine.handoffs) return STALE_SENDER~;
    SenderLease* lease = &engine.handoffs.leases[token.lease - 1];
    if (!lease.active || lease.generation != token.generation || lease.slot >= LIMIT) return STALE_SENDER~;
    HandoffCell* cell = &engine.handoffs.cells[lease.slot];
    if (!cell.occupied || cell.result_type != result_type) return STALE_SENDER~;
    return {engine,cell,lease};
}
fn void unlock_sender(SenderAccess access) @private { access.engine.mx.unlock(); background_directory.mx.unlock(); }
fn SenderToken? clone_sender(SenderToken token, typeid result_type) @private
{
    SenderAccess access = lock_sender(token, result_type)!; defer unlock_sender(access);
    foreach (i, &lease : access.engine.handoffs.leases)
    {
        if (lease.active || lease.generation == ulong::max) continue;
        lease.generation++; lease.slot = access.lease.slot; lease.active = true;
        access.cell.owners++; access.engine.handoffs.live_leases++;
        return {token.engine,lease.generation,token.directory,(uint)i+1};
    }
    return CAPACITY~;
}
fn SenderStatus? sender_status(SenderToken token, typeid result_type) @private
{
    SenderAccess access = lock_sender(token, result_type)!; defer unlock_sender(access);
    return {access.cell.phase,access.cell.owners,access.cell.delivered};
}
fn void? release_sender(SenderToken* token, typeid result_type) @private
{
    if (!token.directory) return;
    SenderAccess access = lock_sender(*token, result_type)!; defer unlock_sender(access);
    access.lease.active = false; access.engine.handoffs.live_leases--; access.cell.owners--; *token = {};
    if (!access.cell.owners && !access.cell.delivered && access.cell.receiving)
    {
        access.cell.phase = HandoffPhase.ABANDONED; access.cell.notify = true; access.engine.signal.set()!!;
    }
    reclaim_handoff(access.cell);
}
fn void? deliver_sender(SenderToken token, typeid result_type, TaskToken* source) @private
{
    if (!source || !source.app || !source.lease || !source.generation) return STALE_TASK~;
    SenderAccess access = lock_sender(token, result_type)!; defer unlock_sender(access);
    if (access.cell.delivered) return ALREADY_DELIVERED~;
    // Opaque identity comparison only. The producer never reads the App or its
    // task/lease tables, and main-thread pumping validates actual type/identity.
    if (source.app != access.engine.app || source.app_identity != access.engine.app_identity) return WRONG_APP~;
    if ((void*)source == (void*)&access.cell.child) return TASK_ALIAS~;
    access.cell.child = *source; *source = {};
    access.cell.delivered = true; access.cell.notify = true;
    if (access.cell.receiving) access.cell.phase = HandoffPhase.DELIVERED;
    access.engine.signal.set()!!;
}
fn bool has_sender_owners(BackgroundEngine* engine) @private
{
    engine.mx.lock()!!; defer engine.mx.unlock(); return engine.handoffs && engine.handoffs.live_leases > 0;
}
fn void release_handoff_task(App* app, TaskToken* token, bool detach) @private
{
    if (!token.app) return;
    // A malformed/stale token owns no live lease. Valid erased tokens are
    // released by their actual type without casting result payloads.
    if (try slot = task_slot_any(*token))
    {
        bool previous = app.global_mutating; app.global_mutating = true; defer app.global_mutating = previous;
        release_task(token, slot.result_type, detach)!!;
    }
    else { *token = {}; }
}
fn void collect_handoff_deliveries(BackgroundEngine* engine) @private
{
    if (!engine.handoffs) return;
    for (uint i = 0; i < LIMIT; i++)
    {
        engine.mx.lock()!!; HandoffCell* cell = &engine.handoffs.cells[i];
        TaskToken child; bool detached;
        if (cell.occupied && !cell.receiving && cell.child.app)
        {
            child = cell.child; cell.child = {}; detached = cell.phase == HandoffPhase.DETACHED;
        }
        reclaim_handoff(cell); engine.mx.unlock();
        release_handoff_task(engine.app, &child, detached);
    }
}
fn void abandon_handoff(void* value, bool detached) @private
{
    HandoffReceiver* receiver = value; BackgroundEngine* engine = receiver.engine;
    engine.mx.lock()!!; HandoffCell* cell = handoff_cell(engine, receiver.id)!!;
    cell.phase = detached ? HandoffPhase.DETACHED : HandoffPhase.CANCELLED;
    engine.mx.unlock();
}
fn void drop_handoff_receiver(void* value) @private
{
    HandoffReceiver* receiver = value; BackgroundEngine* engine = receiver.engine;
    engine.mx.lock()!!; HandoffCell* cell = handoff_cell(engine, receiver.id)!!;
    if (cell.phase != HandoffPhase.DETACHED && cell.phase != HandoffPhase.CONSUMED) cell.phase = HandoffPhase.CANCELLED;
    cell.receiving = false; reclaim_handoff(cell); engine.mx.unlock();
    mem::free(receiver); collect_handoff_deliveries(engine);
}
fn void? notify_handoffs(BackgroundEngine* engine) @private
{
    if (!engine.handoffs) return;
    foreach (&cell : engine.handoffs.cells)
    {
        if (!cell.occupied || !cell.notify) continue;
        if (cell.receiving) (void)wake_task(cell.receiver, true)!;
        cell.notify = false;
    }
}
fn void? validate_handoff_chain(BackgroundEngine* engine, TaskToken child, Waker receiver) @private
{
    // Caller holds engine.mx. Following at most 64 live task identities catches
    // relay cycles without executing polls or touching any result payload.
    for (uint depth = 0; depth < LIMIT; depth++)
    {
        TaskSlot* slot = task_slot_any(child)!;
        Waker current = task_waker(child.app, task_index(child));
        if (current.equals(receiver)) return RENDEZVOUS_CYCLE~;
        if (!slot.handoff.slot) return;
        HandoffCell* next = handoff_cell(engine, slot.handoff)!;
        if (!next.child.app) return;
        child = next.child;
    }
    return RENDEZVOUS_CYCLE~;
}
fn void shutdown_handoffs(BackgroundEngine* engine) @private
{
    if (!engine.handoffs) return;
    Waker[LIMIT] targets; uint count = 0;
    engine.mx.lock()!!;
    foreach (cell : engine.handoffs.cells) { if (cell.occupied && cell.receiving) targets[count++] = cell.receiver; }
    engine.mx.unlock();
    foreach (target : targets[:count]) { if (try slot = waker_slot(target)) cancel_task(engine.app, target.slot - 1); }
    collect_handoff_deliveries(engine);
}
