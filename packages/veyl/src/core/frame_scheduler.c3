module gpui;
import platform::preferences;
fn FrameState*? frame_state(App* app,bool create=true) @private
{
    validate_app(app)!;
    if (app.global_mutating) return GLOBAL_BUSY~;
    if (app.frames || !create) return app.frames;
    ulong now=app.now()!;
    FrameState* state=mem::new(FrameState); state.epoch_ms=now;
    app.frames=state; return state;
}
fn App*? frame_scheduler_app(FrameScheduler scheduler) @private
{
    validate_app(scheduler.app)!;
    if (!scheduler.identity || scheduler.identity!=scheduler.app.identity) return WRONG_APP~;
    if (scheduler.app.global_mutating) return GLOBAL_BUSY~;
    return scheduler.app;
}
fn FrameScheduler? App.frame_scheduler(&self)
{ (void)frame_state(self)!; return {self,self.identity}; }
fn ulong? FrameScheduler.epoch_ms(self)
{ return frame_state(frame_scheduler_app(self)!)!.epoch_ms; }
fn bool? FrameScheduler.reduce_motion(self)
{ return frame_state(frame_scheduler_app(self)!)!.reduce_motion; }
fn void? FrameScheduler.set_reduce_motion(self,bool value)
{
    App* app=frame_scheduler_app(self)!; FrameState* state=frame_state(app)!;
    state.manual_reduce_motion=value;state.motion_policy=platform::preferences::FollowPolicy.MANUAL;
    if (state.reduce_motion==value) return;
    state.reduce_motion=value; app.invalidate()!;
}
fn FrameSlot*? frame_slot(FrameHandle handle) @private
{
    validate_app(handle.app)!;
    if (!handle.identity || handle.identity!=handle.app.identity || !handle.app.frames || !handle.slot || handle.slot>FRAME_LIMIT || !handle.generation) return STALE_FRAME~;
    FrameSlot* slot=&handle.app.frames.slots[handle.slot-1];
    if (!slot.occupied || slot.generation!=handle.generation) return STALE_FRAME~;
    return slot;
}
fn void drop_frame(App* app,FrameSlot* slot) @private
{
    if (!slot.capture) return;
    void* capture=slot.capture; DropFn drop=slot.drop;
    slot.capture=null; slot.payload=null; slot.drop=null; slot.deliver=null;
    bool previous=app.global_mutating; app.global_mutating=true; defer app.global_mutating=previous;
    drop(capture);
}
fn void cancel_frame(App* app,FrameSlot* slot) @private
{
    if (!slot.occupied || slot.phase==FramePhase.CANCELLED) return;
    slot.timer.cancel()!!; slot.phase=FramePhase.CANCELLED;
    if (!slot.running) drop_frame(app,slot);
}
// Like Deferred, this non-retaining generation key is not an App owner.
// Assignment aliases cancellation authority; no implicit capture/App retain.
fn FrameHandle FrameHandle.take(&self) { FrameHandle result=*self; *self={}; return result; }
fn FrameStatus? FrameHandle.status(self)
{ FrameSlot* slot=frame_slot(self)!; return {slot.phase,slot.error}; }
fn void? FrameHandle.cancel(&self)
{
    if (!self.app) return;
    validate_app(self.app)!;
    if (self.identity==self.app.identity && self.app.frames && self.slot && self.slot<=FRAME_LIMIT)
    {
        FrameSlot* slot=&self.app.frames.slots[self.slot-1];
        if (slot.occupied && slot.generation==self.generation) cancel_frame(self.app,slot);
    }
    *self={};
}
fn void FrameHandle.dispose(&self) { if (self.app) self.cancel()!!; }
fn void? FrameHandle.detach(&self) { (void)frame_slot(*self)!; *self={}; }
fn void? FrameScheduler.clear(self)
{
    App* app=frame_scheduler_app(self)!; FrameState* state=app.frames;
    if (!state) return;
    foreach (&slot : state.slots) cancel_frame(app,slot);
}
fn void? FrameScheduler.cancel_all(self) => self.clear();
fn void? frame_close_preflight(App* app) @private
{ if (app.frames && app.frames.delivering) return FRAME_BUSY~; }
fn void frame_close(App* app) @private
{
    if (!app.frames) return;
    foreach (&slot : app.frames.slots) cancel_frame(app,slot);
    mem::free(app.frames); app.frames=null;
}
