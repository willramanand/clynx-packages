module frame_scheduler_checks;
import gpui @public, gpui::frame, animation_checks, ownership, std::io;
alias checks=module animation_checks;
struct Payload { uint id; bool chain,fail,clear; }
alias View=frame::View{Payload};
ulong now_ms;
uint calls; uint[128] order;
gpui::FrameTick last_tick;
View expired;
excuse { FRAME_TEST_FAILED }
fn ulong clock() => now_ms;
fn uint? present(gpui::FrameScheduler scheduler)
{ (void)scheduler.app.take_redraw()!; return scheduler.presented(); }
fn void? callback(View capture,gpui::App* app,gpui::FrameTick tick)
{
    Payload payload=capture.read()!; order[calls++]=payload.id; last_tick=tick; expired=capture;
    checks::check(checks::@fault_is(app.close(),gpui::FRAME_BUSY),"App close rejects before freeing a running frame callback");
    if (payload.chain)
    { gpui::FrameHandle next=frame::schedule{Payload}(app.frame_scheduler()!,{.id=payload.id+1},&callback,0)!; next.detach()!; }
    if (payload.clear) app.frame_scheduler()!.clear()!;
    if (payload.fail) return FRAME_TEST_FAILED~;
}
uint drops;
struct Owned { uint value; }
fn void Owned.dispose(&self) { if (self.value) { drops++; self.value=0; } }
fn Owned? Owned.clone(&self) { if (!self.value) return FRAME_TEST_FAILED~; return *self; }
alias OwnedView=frame::View{Owned};
OwnedView expired_owned;
fn void? owned_callback(OwnedView capture,gpui::App* app,gpui::FrameTick tick)
{ Owned state=capture.take_state()!; state.dispose(); }
fn void? state_callback(OwnedView capture,gpui::App* app,gpui::FrameTick tick)
{
    expired_owned=capture;
    Owned* installed=gpui::frame_payload(capture.scope,Owned)!;
    checks::check(checks::@fault_is(frame::adopt{Owned}(app.frame_scheduler()!,installed,&state_callback),gpui::INVALID_ENTITY_STATE) && installed.value==12,"Running frame capture cannot be alias-adopted into another request");
    Owned copy=capture.clone_owned()!; checks::check(copy.value==12,"Explicit capture clone calls owned value clone"); copy.dispose();
    Owned replacement={13}; capture.adopt_state(&replacement)!;
    checks::check(!replacement.value,"Scoped adoption clears only the successful source");
    Owned taken=capture.take_state()!; checks::check(taken.value==13,"Scoped take transfers the installed capture"); taken.dispose();
    Owned final_value={14}; capture.adopt_state(&final_value)!;
    gpui::FrameHandle self_handle=capture.handle()!; self_handle.cancel()!;
}
struct Nested { gpui::FrameHandle child; }
fn void Nested.dispose(&self) { self.child.dispose(); }
fn void? nested_callback(frame::View{Nested} capture,gpui::App* app,gpui::FrameTick tick) {}
fn void run() @noinline
{
    calls=0; drops=0; order={};
    gpui::App* app=mem::new(gpui::App); defer mem::free(app); now_ms=100; app.init(&clock)!!; (void)app.take_redraw()!!;
    gpui::FrameScheduler scheduler=app.frame_scheduler()!!;
    checks::check(scheduler.epoch_ms()!!==100 && !scheduler.reduce_motion()!! && app.wait_ms()!!==uint::max,"Lazy scheduler has no timer demand or idle wakeup");
    gpui::FrameHandle first=frame::schedule{Payload}(scheduler,{.id=1,.chain=true},&callback)!!;
    checks::check(first.status()!!.phase==gpui::FramePhase.WAITING && app.wait_ms()!!==16 && !app.needs_work()!!,"Frame request uses existing deadline sleep without eager redraw/spin");
    now_ms=115; (void)app.flush()!!;
    checks::check(!calls && present(scheduler)!!==0 && app.wait_ms()!!==1,"An early presentation cannot deliver a waiting frame request");
    now_ms=116; (void)app.flush()!!;
    checks::check(!calls && first.status()!!.phase==gpui::FramePhase.READY && app.wait_ms()!!==0,"Due timer marks ready and invalidates once, never directly invokes callback");
    (void)app.take_redraw()!!;
    checks::check(app.wait_ms()!!==uint::max && !app.needs_work()!!,"Ready request without successful presentation does not force a minimized-window busy loop");
    checks::check(present(scheduler)!!==1 && calls==1 && order[0]==1 && last_tick.now_ms==116 && last_tick.number==1,"Presentation boundary delivers the ready callback with copied timing");
    checks::check(checks::@fault_is(expired.read(),gpui::STALE_FRAME_SCOPE),"Saved callback capture view expires immediately after delivery");
    checks::check(present(scheduler)!!==0 && calls==1,"Callback-created request waits for a later timer/presentation turn");
    (void)app.flush()!!; checks::check(present(scheduler)!!==1 && order[1]==2,"Reentrant frame request delivers on the next presentation");
    gpui::FrameHandle cancelled=frame::schedule{Payload}(scheduler,{.id=3},&callback)!!; gpui::FrameHandle borrowed=cancelled;
    cancelled.cancel()!!; checks::check(borrowed.status()!!.phase==gpui::FramePhase.CANCELLED,"Assignment shares cancellation authority without retaining another callback");
    now_ms=200; (void)app.flush()!!; checks::check(present(scheduler)!!==0 && calls==2,"Cancelled request never reaches user callback");
    gpui::FrameHandle failed=frame::schedule{Payload}(scheduler,{.id=4,.fail=true},&callback,0)!!;
    gpui::FrameHandle following=frame::schedule{Payload}(scheduler,{.id=5},&callback,0)!!;
    (void)app.flush()!!;
    checks::check(checks::@fault_is(present(scheduler),FRAME_TEST_FAILED) && calls==4 && order[2]==4 && order[3]==5 && failed.status()!!.phase==gpui::FramePhase.FAILED && following.status()!!.phase==gpui::FramePhase.COMPLETE,"Callback faults clean captures, preserve batch order and do not wedge following delivery");
    Owned owned={7}; gpui::FrameHandle resource=frame::adopt{Owned}(scheduler,&owned,&owned_callback)!!;
    checks::check(!owned.value && !drops,"Successful explicit capture adoption clears caller without implicit copies"); resource.dispose();
    checks::check(drops==1,"Explicit cancel disposes adopted resource exactly once");
    gpui::FrameHandle[gpui::FRAME_LIMIT] full;
    foreach (&entry : full) *entry=frame::schedule{Payload}(scheduler,{.id=8},&callback)!!;
    Owned retained={9};
    checks::check(checks::@fault_is(frame::adopt{Owned}(scheduler,&retained,&owned_callback),gpui::CAPACITY) && retained.value==9,"Admission capacity fault preserves caller-owned disposable capture");
    retained.dispose(); scheduler.clear()!!;
    foreach (&entry : full) entry.dispose();
    checks::check(app.wait_ms()!!==uint::max && scheduler.presented()!!==0,"clear/cancel_all release pending requests and return scheduler to idle");
    scheduler.set_reduce_motion(true)!!; (void)app.take_redraw()!!;
    checks::check(scheduler.reduce_motion()!! && app.wait_ms()!!==uint::max,"Reduced-motion setting invalidates once without creating periodic frame demand");
    Owned closing={10}; gpui::FrameHandle close_capture=frame::adopt{Owned}(scheduler,&closing,&owned_callback)!!;
    uint before=drops; scheduler.cancel_all()!!;
    checks::check(drops==before+1,"Explicit cancel_all releases child resources before their own Stores/registries close");
    close_capture.dispose(); first.dispose(); borrowed.dispose(); failed.dispose(); following.dispose();
    Owned scoped={12}; before=drops;
    gpui::FrameHandle scoped_handle=frame::adopt{Owned}(scheduler,&scoped,&state_callback,0)!!;
    (void)app.flush()!!; checks::check(present(scheduler)!!==1 && drops==before+4 && scoped_handle.status()!!.phase==gpui::FramePhase.CANCELLED,"Clone/adopt/take/self-cancel release each owned capture exactly once after callback");
    checks::check(checks::@fault_is(expired_owned.clone_owned(),gpui::STALE_FRAME_SCOPE),"Owned captured view expires before cleanup and later reuse"); scoped_handle.dispose();
    Owned nested_source={15}; gpui::FrameHandle child=frame::adopt{Owned}(scheduler,&nested_source,&owned_callback)!!;
    Nested nested={child.take()}; gpui::FrameHandle parent=frame::adopt{Nested}(scheduler,&nested,&nested_callback)!!; before=drops;
    parent.cancel()!!;
    checks::check(drops==before+1 && app.wait_ms()!!==uint::max,"Disposing a captured frame handle can cancel its child during cleanup without reentrant admission");
    Owned preserved={16}; now_ms=ulong::max-1;
    checks::check(checks::@fault_is(frame::adopt{Owned}(scheduler,&preserved,&owned_callback),gpui::TIMER_OVERFLOW) && preserved.value==16,"Deadline overflow preserves caller ownership before publishing any frame"); now_ms=200; preserved.dispose();
    Owned exhausted={17}; ulong old_order=app.frames.order; app.frames.order=ulong::max;
    checks::check(checks::@fault_is(frame::adopt{Owned}(scheduler,&exhausted,&owned_callback),gpui::GENERATION_EXHAUSTED) && exhausted.value==17,"Request-order overflow preserves caller capture and existing queue"); app.frames.order=old_order; exhausted.dispose();
    uint thread=app.thread; app.thread++;
    checks::check(checks::@fault_is(scheduler.clear(),gpui::WRONG_THREAD),"Optimized scheduler guard preserves App thread authority"); app.thread=thread;
    gpui::FrameScheduler foreign={app,app.identity+1}; checks::check(checks::@fault_is(foreign.epoch_ms(),gpui::WRONG_APP),"Foreign scheduler identity rejects before state access");
    Owned closing_pending={18}; gpui::FrameHandle final_pending=frame::adopt{Owned}(scheduler,&closing_pending,&owned_callback)!!; before=drops;
    app.close()!!;
    checks::check(drops==before+1 && checks::@fault_is(final_pending.status(),gpui::APP_CLOSED) && checks::@fault_is(scheduler.presented(),gpui::APP_CLOSED),"App cleanup cancels pending request and closed header rejects non-retaining scheduler/handles");
    io::printn("Frame scheduler V202 passed: demand-driven timer/readiness/presentation, no idle/minimized spin, reentrant cutoff, fault/order cleanup, scoped capture/adoption/cancel/clear and optimized App lifetime checks");
}
