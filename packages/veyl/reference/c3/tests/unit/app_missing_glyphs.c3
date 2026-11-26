// App delivery lifecycle over injected reports; no backend detection claim.
module app_missing_glyph_checks;
import gpui @public, gpui::missing_glyphs, gpui::missing_glyph_capture, gpui::tasks @public;
import text @public, fallback_checks, ownership, std::io;
alias checks=module fallback_checks;
alias Capture=missing_glyph_capture::View{uint};
uint[16] calls,created,drops;
uint reports_seen; bool fail_next;
gpui::MissingGlyphReportView saved_report;
Capture saved_capture;
gpui::Subscription self_subscription,replacement_subscription;
text::TextSystem* callback_system;
excuse { HANDLER_FAILED }
fn void reset()
{ calls={};created={};drops={};reports_seen=0;fail_next=false;saved_report={};saved_capture={};self_subscription={};replacement_subscription={};callback_system=null; }
fn void inject(text::TextSystem* system,String value)
{
    text::MissingGlyph[1] items={text::missing_glyph(value)!!};
    text::MissingGlyphSink sink={system,system.identity}; sink.report(items[..])!!;
}
fn void? ordinary(Capture capture,gpui::MissingGlyphReportView report,gpui::App* app)
{
    uint value=capture.read()!; calls[value]++; reports_seen+=report.count()!;
    saved_report=report; saved_capture=capture;
    checks::check(capture.app()! == app && report.count()!>0,"Callback sees checked foreground App and nonempty copied report batch");
    text::MissingGlyph first=report.get(0)!; text::MissingGlyph[1] short_output={text::missing_glyph("unchanged")!};
    if (report.count()!>1) checks::check(checks::@fault_is(report.copy(short_output[..]),text::TEXT_FULL) && short_output[0].grapheme()!!=="unchanged","Short callback report copy is atomic");
    checks::check(checks::@fault_is(report.get(report.count()!),text::INVALID_TEXT) && first.length>0,"Callback report index admission preserves batch");
    if (fail_next) { fail_next=false; return HANDLER_FAILED~; }
}
fn void delivery_and_replacement() @noinline
{
    reset(); gpui::App app; app.init()!!; text::TextSystem system; system.init()!!;
    uint value=1;
    checks::check(checks::@fault_is(missing_glyphs::adopt{uint}(&app,&value,&ordinary),gpui::TEXT_SERVICE_UNBOUND) && value==1 && !app.tasks,"Unbound registration preserves capture and allocates no worker");
    app.bind_text_system(&system)!!;
    checks::check(!system.state.reporting && checks::@fault_is(system.close(),ownership::OWNERS_REMAIN),"Binding pins checked text-service lifetime without allocating report channel before registration");
    gpui::Subscription first=missing_glyphs::adopt{uint}(&app,&value,&ordinary)!!;
    gpui::MissingGlyphBridge* bridge=gpui::missing_bridge(&app)!!; gpui::Waker worker=bridge.worker;
    checks::check(value==0 && system.state.reporting.active && system.state.reporting.enabled && app.tasks.live_leases==0,"First callback adopts capture and starts one detached receiver worker");
    text::MissingGlyph[3] batch={text::missing_glyph("A")!!,text::missing_glyph("B")!!,text::missing_glyph("A")!!};
    text::MissingGlyphSink sink={&system,system.identity}; sink.report(batch[..])!!; inject(&system,"C");
    checks::check(!calls[1],"Shaping/report publication never invokes callback inline"); (void)app.flush()!!;
    checks::check(calls[1]==1 && reports_seen==3 && checks::@fault_is(saved_report.count(),gpui::STALE_CONTEXT) && checks::@fault_is(saved_capture.read(),gpui::STALE_CONTEXT),"Foreground batch deduplicates and both report/capture views expire at callback exit");
    (void)app.take_redraw()!!; ulong generation=app.tasks.slots[worker.slot-1].poll_generation;
    for (uint i=0;i<5;i++) checks::check(app.flush()!!==0,"Empty App updates do not poll the waiting receiver");
    checks::check(!app.needs_work()!! && app.tasks.slots[worker.slot-1].poll_generation==generation,"Persistent receiver has no periodic wake or idle work");
    inject(&system,"A"); (void)app.flush()!!; checks::check(calls[1]==1,"Cross-report history suppresses duplicates before callbacks");
    ulong reporting_generation=system.state.reporting.generation;
    gpui::Subscription second=missing_glyphs::on_missing_glyphs{uint}(&app,2,&ordinary)!!;
    first.cancel()!!;
    checks::check(system.state.reporting.enabled && system.state.reporting.generation==reporting_generation && gpui::missing_bridge(&app)!!.worker.equals(worker),"Replacement/stale cancellation preserve detection, history and persistent receiver worker");
    inject(&system,"D"); (void)app.flush()!!; checks::check(calls[2]==1 && calls[1]==1,"Queued foreground delivery uses only current callback");
    inject(&system,"old"); system.clear()!!; inject(&system,"D"); (void)app.flush()!!;
    checks::check(calls[2]==2 && reports_seen==5,"Font reset discards old generation and admits fresh repeated grapheme");
    second.cancel()!!; checks::check(!system.state.reporting.enabled && system.state.reporting.generation==reporting_generation+2,"Current cancellation disables sink and resets generation exactly once");
    app.close()!!; checks::check(!system.state.reporting.active && !system.state.reporting.notify && !system.state.reporting_app,"App close releases receiver/notification binding"); system.close()!!;
}
struct Owned { uint id; }
fn Owned owned(uint id) { created[id]++; return {id}; }
fn Owned? Owned.clone(self) { created[self.id]++; return self; }
fn void Owned.dispose(&self) { if (self.id) drops[self.id]++; *self={}; }
alias OwnedCapture=missing_glyph_capture::View{Owned};
fn void? owned_next(OwnedCapture capture,gpui::MissingGlyphReportView report,gpui::App* app)
{ Owned copy=capture.clone_owned()!; calls[copy.id]++; copy.dispose(); }
fn void? replace_inside(OwnedCapture capture,gpui::MissingGlyphReportView report,gpui::App* app)
{
    Owned copy=capture.clone_owned()!; calls[copy.id]++; copy.dispose();
    Owned next=owned(2); replacement_subscription=missing_glyphs::adopt{Owned}(app,&next,&owned_next)!;
    checks::check(!next.id && drops[1]==1,"In-flight old capture stays alive across replacement");
    copy=capture.clone_owned()!; checks::check(copy.id==1 && report.count()! == 1,"Old lexical capture/report remain valid after callback replacement"); copy.dispose();
    inject(callback_system,"next");
    checks::check(checks::@fault_is(app.unbind_text_system(),gpui::BORROW_CONFLICT),"Unbind rejects freeing a service during its foreground callback");
}
fn void? cancel_inside(OwnedCapture capture,gpui::MissingGlyphReportView report,gpui::App* app)
{
    ulong generation=callback_system.state.reporting.generation; self_subscription.cancel()!;
    checks::check(!callback_system.state.reporting.enabled && callback_system.state.reporting.generation==generation+1 && !drops[3],"Self cancellation detaches sink/reset before disposal while preserving executing payload");
    Owned copy=capture.clone_owned()!; calls[copy.id]++; copy.dispose(); saved_report=report;
    checks::check(report.count()! == 1,"Self-cancelled lexical report remains usable until callback returns");
}
fn void in_flight_lifetime() @noinline
{
    reset();gpui::App app;app.init()!!;text::TextSystem system;system.init()!!;app.bind_text_system(&system)!!;callback_system=&system;
    Owned value=owned(1); gpui::Subscription first=missing_glyphs::adopt{Owned}(&app,&value,&replace_inside)!!;
    inject(&system,"first");(void)app.flush()!!;
    checks::check(calls[1]==1 && !calls[2] && created[1]==3 && drops[1]==3,"Replacement disposes old payload exactly after lexical delivery, with explicit owned clones balanced");
    first.cancel()!!;(void)app.flush()!!;checks::check(calls[2]==1,"Report produced inside old callback reaches replacement on later foreground update");replacement_subscription.cancel()!!;
    checks::check(created[2]==drops[2],"Replacement capture and explicit callback clone dispose once");
    value=owned(3);self_subscription=missing_glyphs::adopt{Owned}(&app,&value,&cancel_inside)!!;
    inject(&system,"cancel");(void)app.flush()!!;
    checks::check(created[3]==drops[3] && calls[3]==1 && checks::@fault_is(saved_report.count(),gpui::STALE_CONTEXT),"Self-cancelled capture is retired once at callback exit and report cannot escape");
    app.close()!!;system.close()!!;
}
fn void? cancel_worker(Capture capture,gpui::MissingGlyphReportView report,gpui::App* app)
{ checks::check(checks::@fault_is(app.cancel_tasks(),gpui::REENTRANT_FLUSH),"Whole-executor cancellation preserves established reentrant-flush guard"); checks::check(capture.read()! == 2 && report.count()! == 1,"Rejected executor cancellation leaves lexical capture/report valid"); }
fn void errors_and_wakes() @noinline
{
    reset();gpui::App app;app.init()!!;text::TextSystem system;system.init()!!;app.bind_text_system(&system)!!;
    gpui::Subscription subscription=missing_glyphs::on_missing_glyphs{uint}(&app,1,&ordinary)!!;(void)app.flush()!!;(void)app.take_redraw()!!;
    app.effect_count=gpui::EFFECT_LIMIT;inject(&system,"capacity");app.effect_count=0;
    checks::check(app.needs_work()!! && gpui::missing_bridge(&app)!!.needs_wake,"A saturated effect queue retains notification authority without blocking report publisher");
    (void)app.flush()!!;checks::check(calls[1]==1,"Foreground flush retries retained wake after capacity becomes available");
    app.global_mutating=true;inject(&system,"mutating");app.global_mutating=false;(void)app.take_redraw()!!;
    checks::check(app.needs_work()!!,"Global-mutation wake rejection preserves pending foreground work");(void)app.flush()!!;
    fail_next=true;inject(&system,"error");checks::check(checks::@fault_is(app.flush(),HANDLER_FAILED),"Callback fault reaches App.flush");
    checks::check(app.flush()!!==0 && system.state.reporting.active,"Callback fault is consumed once while receiver remains alive");inject(&system,"retry");(void)app.flush()!!;checks::check(calls[1]==4,"Later report still reaches the same callback after fault");
    ulong generation=system.state.reporting.generation;system.state.reporting.generation=ulong::max;
    checks::check(checks::@fault_is(subscription.cancel(),text::MISSING_GLYPH_GENERATION_EXHAUSTED) && subscription.app && system.state.reporting.enabled,"Cancel reset overflow preserves current subscription and installed sink atomically");system.state.reporting.generation=generation;subscription.cancel()!!;
    subscription=missing_glyphs::on_missing_glyphs{uint}(&app,2,&cancel_worker)!!;inject(&system,"stop worker");(void)app.flush()!!;app.cancel_tasks()!!;
    checks::check(!system.state.reporting.active && !system.state.reporting.enabled && checks::@fault_is(missing_glyphs::on_missing_glyphs{uint}(&app,3,&ordinary),gpui::TEXT_SERVICE_CLOSED),"Explicit task shutdown closes the persistent service and rejects reopening a consumed receiver");
    subscription.cancel()!!;app.unbind_text_system()!!;app.close()!!;system.close()!!;
}
uint noop;
fn void drop_noop(void* ignored) {}
fn void drop_bulk_owned(void* state) { Owned* value=state; value.dispose(); }
fn void bulk_cancellation() @noinline
{
    reset();gpui::App app;app.init()!!;text::TextSystem system;system.init()!!;app.bind_text_system(&system)!!;
    Owned earlier=owned(5);gpui::Subscription observer=gpui::subscribe(&app,{},{},&earlier,null,&drop_bulk_owned,false)!!;
    Owned value=owned(6);gpui::Subscription subscription=missing_glyphs::adopt{Owned}(&app,&value,&owned_next)!!;
    gpui::MissingGlyphBridge* bridge=gpui::missing_bridge(&app)!!;
    ulong generation=system.state.reporting.generation;system.state.reporting.generation=ulong::max;
    checks::check(checks::@fault_is(app.cancel_subscriptions(),text::MISSING_GLYPH_GENERATION_EXHAUSTED),"Bulk cancellation returns reporting generation exhaustion before cancelling slots");
    checks::check(observer.status()!!.phase==gpui::SubscriptionPhase.ACTIVE && subscription.status()!!.phase!=gpui::SubscriptionPhase.CANCELLED && !drops[5] && !drops[6],"Rejected bulk cancellation preserves earlier observer and current owned callback captures");
    checks::check(system.state.reporting.enabled && system.state.reporting.generation==ulong::max && bridge.current.slot==subscription.slot && bridge.current.generation==subscription.generation,"Rejected bulk cancellation preserves installed sink and current registration");
    system.state.reporting.generation=generation;app.cancel_subscriptions()!!;
    checks::check(!system.state.reporting.enabled && system.state.reporting.generation==generation+1 && !bridge.current.app,"Bulk cancellation disables current sink and resets its generation once");
    checks::check(observer.status()!!.phase==gpui::SubscriptionPhase.CANCELLED && subscription.status()!!.phase==gpui::SubscriptionPhase.CANCELLED && created[5]==1 && drops[5]==1 && created[6]==1 && drops[6]==1,"Successful bulk cancellation retires both captures exactly once");
    app.cancel_subscriptions()!!;observer.cancel()!!;subscription.cancel()!!;app.close()!!;system.close()!!;
    checks::check(drops[5]==1 && drops[6]==1,"Repeated bulk cancellation and teardown do not dispose captures again");
}
fn void receiver_terminal_edges() @noinline
{
    reset();gpui::App app;app.init()!!;text::TextSystem system;system.init()!!;app.bind_text_system(&system)!!;
    gpui::Subscription subscription=missing_glyphs::on_missing_glyphs{uint}(&app,1,&ordinary)!!;
    gpui::MissingGlyphBridge* bridge=gpui::missing_bridge(&app)!!;gpui::Waker worker=bridge.worker;
    inject(&system,"closed");system.state.reporting.closed=true;(void)app.flush()!!;
    checks::check(!calls[1] && !app.tasks.slots[worker.slot-1].occupied && bridge.finished && !bridge.worker.app,"Closed receiver completes and reclaims detached worker before binding teardown");
    checks::check(!system.state.reporting.active && !system.state.reporting.notify && !system.state.reporting.notify_state,"Closed receiver detaches notification authority before bridge release");
    app.unbind_text_system()!!;app.cancel_tasks()!!;subscription.cancel()!!;app.close()!!;system.close()!!;

    reset();app={};system={};app.init()!!;system.init()!!;app.bind_text_system(&system)!!;
    subscription=missing_glyphs::on_missing_glyphs{uint}(&app,1,&ordinary)!!;
    bridge=gpui::missing_bridge(&app)!!;worker=bridge.worker;bridge.delivery_generation=ulong::max;
    inject(&system,"exhausted");checks::check(checks::@fault_is(app.flush(),gpui::GENERATION_EXHAUSTED),"Delivery generation ceiling reports one foreground failure");
    checks::check(!calls[1] && !app.tasks.slots[worker.slot-1].occupied && bridge.finished && !bridge.needs_wake && !system.state.reporting.notify,"Delivery generation failure reclaims detached worker and notification authority");
    (void)app.take_redraw()!!;ulong polls=app.tasks.slots[worker.slot-1].poll_generation;
    for (uint i=0;i<3;i++) checks::check(app.flush()!!==0,"Exhausted delivery failure is consumed without repeated foreground work");
    checks::check(!app.needs_work()!! && app.tasks.slots[worker.slot-1].poll_generation==polls,"Exhausted detached receiver has no idle wake loop");
    app.unbind_text_system()!!;app.cancel_tasks()!!;subscription.cancel()!!;app.close()!!;system.close()!!;
}
fn void admission_and_cleanup() @noinline
{
    reset();gpui::App app,other;app.init()!!;other.init()!!;text::TextSystem system;system.init()!!;
    checks::check(checks::@fault_is(app.bind_text_system(null),text::INVALID_TEXT),"Null text service rejected before dereference");app.bind_text_system(&system)!!;
    checks::check(checks::@fault_is(other.bind_text_system(&system),gpui::TEXT_SERVICE_BOUND) && checks::@fault_is(app.bind_text_system(&system),gpui::TEXT_SERVICE_BOUND),"A text receiver has one checked App binding");
    uint thread=system.thread;system.thread++;uint preserved=7;checks::check(checks::@fault_is(missing_glyphs::adopt{uint}(&app,&preserved,&ordinary),text::WRONG_THREAD) && preserved==7,"Binding registration validates text-service thread before capture/receiver acquisition");system.thread=thread;
    gpui::Subscription[gpui::LIMIT] observers;foreach (&entry:observers) *entry=gpui::subscribe(&app,{},{},&noop,null,&drop_noop,false)!!;
    Owned value=owned(4);checks::check(checks::@fault_is(missing_glyphs::adopt{Owned}(&app,&value,&owned_next),gpui::CAPACITY) && value.id==4 && !system.state.reporting && !app.tasks,"Observer exhaustion preserves owned capture and leaves reporting/worker lazy");foreach (&entry:observers)entry.cancel()!!;
    tasks::Task{uint}[gpui::LIMIT] ready_tasks;foreach (&entry:ready_tasks){uint output=1;*entry=gpui::tasks::ready_adopt{uint}(&app,&output)!!;}
    checks::check(checks::@fault_is(missing_glyphs::adopt{Owned}(&app,&value,&owned_next),gpui::CAPACITY) && value.id==4 && !system.state.reporting,"Task exhaustion preflights before exclusive receiver acquisition");foreach (&entry:ready_tasks)entry.release()!!;
    gpui::Subscription subscription=missing_glyphs::adopt{Owned}(&app,&value,&owned_next)!!;
    checks::check(!value.id,"Successful retry consumes previously preserved payload once");app.close()!!;
    checks::check(created[4]==drops[4] && !system.state.reporting_app && !system.state.reporting.active,"App closure retires live subscription, detached job and text dependency exactly once");system.close()!!;other.close()!!;
    gpui::App unavailable;unavailable.init()!!;text::TextSystem occupied;occupied.init()!!;text::MissingGlyphReceiver receiver;(void)occupied.take_missing_glyph_receiver(&receiver)!!;unavailable.bind_text_system(&occupied)!!;
    uint payload=7;checks::check(checks::@fault_is(missing_glyphs::adopt{uint}(&unavailable,&payload,&ordinary),gpui::MISSING_RECEIVER_UNAVAILABLE) && payload==7,"Externally consumed receiver leaves callback capture intact");
    unavailable.unbind_text_system()!!;text::MissingGlyph[1] receiver_output;checks::check(receiver.poll(receiver_output[..])!!.state==text::MissingGlyphPollState.PENDING,"Unbinding unavailable service does not close another receiver owner");receiver.release()!!;unavailable.close()!!;occupied.close()!!;
}
fn void run()
{
    delivery_and_replacement();in_flight_lifetime();errors_and_wakes();bulk_cancellation();receiver_terminal_edges();admission_and_cleanup();
    io::printn("App missing-glyph V270 checks passed: deferred generation-aware delivery, replacement/self-cancel capture lifetime, bounded wake retry, errors and detached receiver cleanup; reports injected, no native detection claim");
}
