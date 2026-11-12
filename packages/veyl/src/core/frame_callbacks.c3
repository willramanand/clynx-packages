module gpui;
struct FrameTimer @private { FrameHandle handle; }
fn void drop_frame_timer(void* capture) @private { mem::free(capture); }
fn bool? frame_timer_ready(void* capture,App* app,Deferred timer) @private
{
    FrameTimer* wake=capture;
    if (wake.handle.identity!=app.identity || !app.frames || !wake.handle.slot || wake.handle.slot>FRAME_LIMIT) return false;
    FrameSlot* slot=&app.frames.slots[wake.handle.slot-1];
    if (!slot.occupied || slot.generation!=wake.handle.generation || slot.phase!=FramePhase.WAITING) return false;
    slot.phase=FramePhase.READY; slot.timer={}; app.invalidate()!;
    return true;
}
fn FrameAdmission? admit_frame(FrameScheduler scheduler,void* source,uint delay_ms) @private
{
    App* app=frame_scheduler_app(scheduler)!;
    FrameState* state=app.frames; bool fresh=!state;
    if (fresh) { state=mem::new(FrameState); }
    bool admitted=false; defer { if (fresh && !admitted) mem::free(state); }
    if (state.order==ulong::max) return GENERATION_EXHAUSTED~;
    uint chosen=FRAME_LIMIT;
    foreach (index,slot : state.slots)
    {
        if (source && slot.payload==source) return INVALID_ENTITY_STATE~;
        if (chosen!=FRAME_LIMIT || slot.running || (slot.occupied && (slot.phase==FramePhase.WAITING || slot.phase==FramePhase.READY || slot.phase==FramePhase.RUNNING)) || slot.generation==ulong::max) continue;
        chosen=(uint)index;
    }
    if (chosen==FRAME_LIMIT) return CAPACITY~;
    TimerAdmission timer=admit_timer(app,source,delay_ms,true)!;
    if (fresh) state.epoch_ms=timer.time.now;
    admitted=true; return {app,state,timer,chosen,fresh,false};
}
fn FrameHandle publish_frame(FrameAdmission* admission,typeid value_type,void* capture,void* payload,FrameDeliver deliver,DropFn drop) @private
{
    App* app=admission.app; FrameState* state=admission.state; uint index=admission.slot;
    FrameSlot* slot=&state.slots[index];
    ulong generation=slot.generation+1; ulong order=state.order+1;
    FrameHandle handle={app,app.identity,generation,index+1};
    FrameTimer* wake=mem::new(FrameTimer); wake.handle=handle;
    Deferred timer=publish_deferred(app,admission.timer.index,{},FrameTimer,wake,wake,&frame_timer_ready,&drop_frame_timer,true,admission.timer.time.deadline,admission.timer.time.now);
    *slot={.capture=capture,.payload=payload,.value_type=value_type,.deliver=deliver,.drop=drop,.timer=timer,.generation=generation,.order=order,.phase=FramePhase.WAITING,.occupied=true};
    state.order=order; app.frames=state; admission.published=true; return handle;
}
fn void*? frame_payload(FrameScope scope,typeid type) @private
{
    FrameSlot* slot=frame_slot(scope.handle)!;
    if (!scope.handle.app.frames.delivering || !slot.running || !scope.serial || slot.serial!=scope.serial || slot.value_type!=type || !slot.payload) return STALE_FRAME_SCOPE~;
    return slot.payload;
}
fn uint? deliver_frame_callbacks(App* app)
{
    validate_app(app)!;
    if (app.flushing || app.active_scopes || app.global_mutating) return BORROW_CONFLICT~;
    FrameState* state=app.frames; if (!state) return 0;
    if (state.delivering) return FRAME_BUSY~;
    uint[FRAME_LIMIT] indices; ulong[FRAME_LIMIT] generations; uint count=0;
    foreach (index,slot : state.slots)
    {
        if (!slot.occupied || slot.phase!=FramePhase.READY) continue;
        uint position=count;
        while (position && state.slots[indices[position-1]].order>slot.order) { indices[position]=indices[position-1]; generations[position]=generations[position-1]; position--; }
        indices[position]=(uint)index; generations[position]=slot.generation; count++;
    }
    if (!count) return 0;
    if (state.number==ulong::max) return GENERATION_EXHAUSTED~;
    ulong now=app.now()!;
    if (now<state.epoch_ms || (state.has_presented && now<state.last_ms)) return INVALID_FRAME_CLOCK~;
    FrameTick tick={now,state.has_presented ? now-state.last_ms : 0,state.number+1,state.reduce_motion};
    state.number++; state.last_ms=now; state.has_presented=true;
    state.delivering=true; defer state.delivering=false;
    uint delivered=0; fault first_error;
    foreach (n,index : indices[:count])
    {
        FrameSlot* slot=&state.slots[index];
        if (!slot.occupied || slot.generation!=generations[n] || slot.phase!=FramePhase.READY) continue;
        // Generation changes on reuse; one invocation serial per request.
        slot.serial=1; slot.running=true; slot.phase=FramePhase.RUNNING;
        FrameScope scope={{app,app.identity,slot.generation,index+1},slot.serial};
        fault error; if (catch err=slot.deliver(slot.capture,app,scope,tick)) error=err;
        slot.running=false; slot.error=error;
        if (error) { slot.phase=FramePhase.FAILED; if (!first_error) first_error=error; }
        else if (slot.phase!=FramePhase.CANCELLED) { slot.phase=FramePhase.COMPLETE; }
        drop_frame(app,slot); delivered++;
    }
    if (first_error) return first_error~;
    return delivered;
}
fn uint? FrameScheduler.presented(self) => deliver_frame_callbacks(frame_scheduler_app(self)!);
