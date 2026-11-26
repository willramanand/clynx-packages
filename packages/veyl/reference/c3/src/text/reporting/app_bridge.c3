// App.on_missing_glyphs adapts GPUI app.rs, Zed Industries, Apache-2.0,
// f0d896f2c18a543335eb155f729d36b624695591. Main-thread C3 binding, explicit
// Subscription/capture cleanup and bounded foreground scheduling are original.
module gpui;
import text @public, text::backend @public, ownership;
excuse { TEXT_SERVICE_UNBOUND,TEXT_SERVICE_BOUND,TEXT_SERVICE_CLOSED,MISSING_RECEIVER_UNAVAILABLE }
struct MissingGlyphBridge @private
{
    App* app; ulong app_identity,identity,delivery_generation;
    text::TextSystem* system; ulong system_identity;
    text::MissingGlyphReceiver receiver;
    Subscription current,delivering; Waker worker;
    text::MissingGlyph[] batch; uint count;
    bool running,finished,needs_wake; fault error;
}
struct MissingGlyphPump @private { MissingGlyphBridge* bridge; }
struct MissingGlyphPumpOutput @private { uint reserved; }
ulong next_missing_binding=1;
struct TextSystemBinding { text::TextSystem* system; ulong identity; bool found; }
fn TextSystemBinding? App.text_system_binding(&self)
{
    validate_app(self)!;
    if (!self.text_service.state) return {};
    MissingGlyphBridge* bridge=missing_bridge(self)!;
    return {bridge.system,bridge.identity,true};
}
fn bool same_missing_registration(Subscription a,Subscription b) @private
{ return a.app==b.app && a.app_identity==b.app_identity && a.generation==b.generation && a.slot==b.slot; }
fn MissingGlyphBridge*? missing_bridge(App* app) @private
{
    validate_app(app)!;
    if (!app.text_service.state || app.text_service.close!=&close_missing_binding) return TEXT_SERVICE_UNBOUND~;
    MissingGlyphBridge* bridge=app.text_service.state;
    if (bridge.app!=app || bridge.app_identity!=app.identity) return WRONG_APP~;
    text::text_system_ok(bridge.system)!;
    if (bridge.system_identity!=bridge.system.identity || bridge.system.state.reporting_app!=(uptr)app || bridge.system.state.reporting_app_identity!=app.identity) return WRONG_APP~;
    return bridge;
}
fn void shutdown_missing_bridge(MissingGlyphBridge* bridge) @private
{
    if (bridge.finished) return;
    text::text_system_ok(bridge.system)!!;
    text::MissingGlyphReporting* reports=bridge.system.state.reporting;
    if (reports && reports.notify_state==bridge) { reports.notify=null; reports.notify_state=null; }
    if (bridge.receiver.system)
    {
        // Final receiver shutdown needs no generation increment: all queued
        // authority is closed, even at the generation ceiling.
        text::backend::set_missing_glyph_sink(bridge.system,{}); reports.enabled=false;
        bridge.receiver.dispose();
    }
    bridge.finished=true; bridge.needs_wake=false; bridge.worker={};
}
fn void drop_missing_pump(void* state) @private
{ MissingGlyphPump* pump=state; shutdown_missing_bridge(pump.bridge); mem::free(pump); }
fn void drop_missing_pump_output(void* value) @private { mem::free(value); }
fn void wake_missing_bridge(void* state) @private
{
    MissingGlyphBridge* bridge=state;
    if (!bridge.needs_wake || bridge.finished || !bridge.worker.app) return;
    bool? result=bridge.worker.wake();
    if (try ready=result) { if (ready) bridge.needs_wake=false; }
    // A full effect queue/global mutation cannot block shaping. needs_work and
    // flush retry the retained wake after ordinary work makes room.
}
fn void notify_missing_bridge(void* state) @private
{ MissingGlyphBridge* bridge=state; if (bridge.finished) return; bridge.needs_wake=true; wake_missing_bridge(state); }
fn bool missing_bridge_pending(void* state) @private
{ MissingGlyphBridge* bridge=state; return !bridge.finished && bridge.needs_wake; }
fn fault missing_bridge_error(void* state) @private
{ MissingGlyphBridge* bridge=state; fault error=bridge.error; bridge.error={}; return error; }
fn TaskPoll? poll_missing_bridge(void* state,PollToken context) @private
{
    MissingGlyphBridge* bridge=((MissingGlyphPump*)state).bridge;
    if (bridge.finished) return TaskPoll.PENDING;
    if (bridge.delivery_generation==ulong::max)
    { if (!bridge.error) bridge.error=GENERATION_EXHAUSTED; return GENERATION_EXHAUSTED~; }
    bridge.needs_wake=false;
    text::MissingGlyphPoll? received=bridge.receiver.poll(bridge.batch);
    if (catch error=received) { if (!bridge.error) bridge.error=error; return error~; }
    text::MissingGlyphPoll result=received;
    if (result.state==text::MissingGlyphPollState.CLOSED)
    {
        poll_slot(context,MissingGlyphPump,MissingGlyphPumpOutput)!.has_output=true;
        return TaskPoll.READY;
    }
    if (!result.count || !bridge.current.app) return TaskPoll.PENDING;
    Subscription registration=bridge.current;
    ObserverSlot* slot=&bridge.app.observers[registration.slot-1];
    if (!slot.active || slot.generation!=registration.generation || slot.kind!=EffectKind.MISSING_GLYPH || !slot.state || !slot.deliver) return TaskPoll.PENDING;
    bridge.count=result.count; bridge.delivery_generation++; bridge.delivering=registration; bridge.running=true; slot.running=true;
    if (catch error=slot.deliver(slot.state,bridge.app)) { if (!bridge.error) bridge.error=error; }
    slot.running=false; bridge.running=false; bridge.delivering={}; bridge.count=0;
    if (!slot.active) cancel_slot(bridge.app,registration.slot-1);
    return TaskPoll.PENDING;
}
fn void? prepare_missing_worker(MissingGlyphBridge* bridge) @private
{
    if (bridge.finished) return TEXT_SERVICE_CLOSED~;
    if (bridge.worker.app) return;
    TaskAdmission admission=task_room(bridge.app)!;
    text::MissingGlyphReceiver receiver;
    if (!bridge.system.take_missing_glyph_receiver(&receiver)!) return MISSING_RECEIVER_UNAVAILABLE~;
    bridge.receiver=receiver.take(); bridge.batch=mem::new_array(text::MissingGlyph,text::MISSING_GLYPH_LIMIT);
    MissingGlyphPump* pump=mem::new(MissingGlyphPump); pump.bridge=bridge;
    TaskToken token=publish_task(bridge.app,admission,MissingGlyphPump,MissingGlyphPumpOutput,pump,pump,mem::new(MissingGlyphPumpOutput),&drop_missing_pump,&drop_missing_pump_output,&poll_missing_bridge);
    bridge.worker=task_waker(bridge.app,task_index(token));
    release_task(&token,MissingGlyphPumpOutput,true)!!;
    text::MissingGlyphReporting* reports=bridge.system.state.reporting;
    reports.notify_state=bridge; reports.notify=&notify_missing_bridge;
}
fn void close_missing_binding(void* state) @private
{
    MissingGlyphBridge* bridge=state;
    if (bridge.worker.app)
    {
        Waker worker=bridge.worker;
        if (try slot=waker_slot(worker)) cancel_task(bridge.app,worker.slot-1);
    }
    shutdown_missing_bridge(bridge);
    bridge.current.cancel()!!;
    bridge.system.state.reporting_app=0; bridge.system.state.reporting_app_identity=0;
    mem::free(bridge.batch); mem::free(bridge);
}
fn void? App.bind_text_system(&self,text::TextSystem* system)
{
    if (!system) return text::INVALID_TEXT~;
    validate_app(self)!; text::text_system_ok(system)!;
    if (self.global_mutating) return GLOBAL_BUSY~;
    if (self.flushing || self.active_scopes || (self.current_windows && self.current_windows.depth)) return BORROW_CONFLICT~;
    if (self.text_service.state || system.state.reporting_app) return TEXT_SERVICE_BOUND~;
    if (next_missing_binding==ulong::max) return GENERATION_EXHAUSTED~;
    MissingGlyphBridge* bridge=mem::new(MissingGlyphBridge);
    bridge.app=self; bridge.app_identity=self.identity; bridge.identity=next_missing_binding++;
    bridge.system=system; bridge.system_identity=system.identity;
    self.text_service={bridge,&wake_missing_bridge,&close_missing_binding,&missing_bridge_pending,&missing_bridge_error};
    system.state.reporting_app=(uptr)self; system.state.reporting_app_identity=self.identity;
}
fn void? App.unbind_text_system(&self)
{
    MissingGlyphBridge* bridge=missing_bridge(self)!;
    if (bridge.system.state.window_services) return ownership::OWNERS_REMAIN~;
    if (self.global_mutating) return GLOBAL_BUSY~;
    if (self.flushing || self.active_scopes || (self.current_windows && self.current_windows.depth)) return BORROW_CONFLICT~;
    close_missing_binding(bridge); self.text_service={};
}
