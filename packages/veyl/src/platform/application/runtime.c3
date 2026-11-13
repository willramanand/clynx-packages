module platform::application;
import gpui @public, platform::application::adapter @public;
ulong next_runtime_identity=1;
fn State*? runtime_state(Runtime* runtime) @private
{
    if (!runtime || !runtime.anchor || runtime.closed || !runtime.state) return CLOSED~;
    if (runtime.anchor!=runtime) return MOVED~;
    gpui::validate_app(runtime.app)!;
    if (runtime.app_identity!=runtime.app.identity) return gpui::WRONG_APP~;
    if (runtime.state.closing || runtime.state.mutating) return BUSY~;
    return runtime.state;
}
fn void? init_driver(Runtime* runtime,gpui::App* app,QuitFn quit,PowerDriver power={}) @private
{
    if (!runtime || runtime.anchor) return gpui::ALREADY_INITIALIZED~;
    gpui::validate_app(app)!;
    if (!quit) return gpui::INVALID_CALLBACK~;
    if (next_runtime_identity==ulong::max || app.live_resources==uint::max) return GENERATION_EXHAUSTED~;
    State* state=mem::new(State); state.menu_revision=1; state.quit=quit; state.power_driver=power;
    *runtime={runtime,app,app.identity,next_runtime_identity++,state,false}; app.live_resources++;
}
fn void? Runtime.init(&self,gpui::App* app) => init_driver(self,app,&adapter::post_quit,system_power_driver());
fn Status? Runtime.status(&self)
{ State* state=runtime_state(self)!; return {state.phase,state.quit_requested,state.quit_posted,state.last_error,state.menu_revision}; }
fn void retire_callback(State* state,uint index) @private
{
    CallbackRecord old=state.callbacks[index]; state.callbacks[index]={};
    if (old.capture && (!state.invocation.active || state.invocation.capture!=old.capture)) old.drop(old.capture);
}
fn void? Runtime.close(&self)
{
    State* state=runtime_state(self)!;
    if (state.busy) return BUSY~;
    state.closing=true;
    state.quit_deferred.cancel()!;
    retire_power_source(state);
    for (uint i=0;i<CALLBACK_COUNT;i++) retire_callback(state,i);
    self.app.live_resources--; mem::free(state); self.state=null; self.closed=true;
}
// Resource marker also closes generic read/copy routes. No implicit destructor.
fn void Runtime.dispose(&self) { if (self.anchor && !self.closed) self.close()!!; }
fn CallbackToken? register_callback(Runtime* runtime,CallbackKind kind,void* capture,void* payload,typeid value_type,DeliverFn deliver,DropFn drop) @private
{
    State* state=runtime_state(runtime)!;
    if ((uint)kind>=CALLBACK_COUNT || !capture || !payload || !deliver || !drop) return gpui::INVALID_CALLBACK~;
    if (kind==CallbackKind.LAUNCH && state.phase!=Phase.CREATED) return INVALID_PHASE~;
    if (kind==CallbackKind.SYSTEM_SLEEP || kind==CallbackKind.SYSTEM_WAKE) validate_power_phase(state)!;
    if (state.callback_generation==ulong::max) return GENERATION_EXHAUSTED~;
    if (kind==CallbackKind.SYSTEM_SLEEP || kind==CallbackKind.SYSTEM_WAKE) ensure_power_source(state)!;
    state.mutating=true; defer state.mutating=false;
    retire_callback(state,(uint)kind);
    ulong generation=++state.callback_generation;
    state.callbacks[(uint)kind]={capture,payload,value_type,deliver,drop,generation,true};
    return {runtime,runtime.identity,generation,kind};
}
fn void? admit_callback(Runtime* runtime,CallbackKind kind,void* source) @private
{
    State* state=runtime_state(runtime)!;
    if ((uint)kind>=CALLBACK_COUNT || !source) return INVALID_CAPTURE~;
    if (kind==CallbackKind.LAUNCH && state.phase!=Phase.CREATED) return INVALID_PHASE~;
    if (kind==CallbackKind.SYSTEM_SLEEP || kind==CallbackKind.SYSTEM_WAKE) validate_power_phase(state)!;
    if (state.callback_generation==ulong::max) return GENERATION_EXHAUSTED~;
    if (state.invocation.active && state.invocation.payload==source) return INVALID_CAPTURE~;
    foreach (slot : state.callbacks) if (slot.payload==source) return INVALID_CAPTURE~;
}
fn void? CallbackToken.unsubscribe(&self)
{
    State* state=runtime_state(self.runtime)!;
    if (self.identity!=self.runtime.identity || (uint)self.kind>=CALLBACK_COUNT) return STALE_CALLBACK~;
    CallbackRecord slot=state.callbacks[(uint)self.kind];
    if (!slot.active || !self.generation || slot.generation!=self.generation) return STALE_CALLBACK~;
    state.mutating=true; defer state.mutating=false;
    retire_callback(state,(uint)self.kind); *self={};
}
fn void*? callback_payload(CallbackScope scope,typeid value_type) @private
{
    State* state=runtime_state(scope.runtime)!;
    Invocation current=state.invocation;
    if (scope.identity!=scope.runtime.identity || !current.active || current.serial!=scope.serial || current.kind!=scope.kind || current.value_type!=value_type) return STALE_CALLBACK~;
    return current.payload;
}
fn bool? invoke(Runtime* runtime,Event event) @private
{
    State* state=runtime_state(runtime)!;
    if (state.busy) return BUSY~;
    CallbackRecord slot=state.callbacks[(uint)event.kind]; if (!slot.active) return false;
    if (state.invocation_generation==ulong::max) return GENERATION_EXHAUSTED~;
    ulong serial=++state.invocation_generation;
    state.busy=true; state.invocation={slot.capture,slot.payload,slot.value_type,serial,event.kind,true};
    bool result; fault error;
    bool? delivered=slot.deliver(slot.capture,runtime,{runtime,runtime.identity,serial,event.kind},event);
    if (catch failure=delivered) { error=failure; }
    else { result=delivered; }
    // The delivered capture stays live through self-replacement/unsubscribe.
    state.invocation={}; state.busy=false;
    CallbackRecord current=state.callbacks[(uint)event.kind];
    if (!current.active || current.generation!=slot.generation) { state.mutating=true; slot.drop(slot.capture); state.mutating=false; }
    if (error) { state.last_error=error; return error~; }
    return result;
}
