// Explicit owned payload wrapper around the existing bounded physical resolver.
// Pending input rematches the current map, as in pinned key_dispatch.rs:482-549
// and window.rs:6381-6390,6482-6501. Legacy physical-resolver APIs are unchanged.
// Snapshot pins protect pending values; each delivered command semantically clones.
module input::typed_bindings;
import gpui,gpui::action,input::bindings;
struct Delivery
{
    bindings::DeliveryKind kind;
    bindings::Sequence keys;bindings::Context context;bindings::Evidence evidence;
    Value action;bindings::Stroke stroke;bool repeat;
}
struct Resolution
{Delivery[bindings::SEQUENCE_LIMIT+2] storage;uint count;bool pending,cancelled;}
fn void Resolution.release(&self)
{
    foreach(&delivery:self.storage[:self.count])if(delivery.action.kind!=ValueKind.NONE)delivery.action.release()!!;
    *self={};
}
fn Resolution Resolution.take(&self) {Resolution result=*self;*self={};return result;}
struct Resolver { bindings::Resolver routing; Keymap captured;bool has_capture,busy; }
fn Resolver? resolver(uint timeout_ms=1000) {return {.routing=bindings::resolver(timeout_ms)!};}
fn void? Resolver.validate(&self)
{
    if(!self || self.busy || !self.routing.valid() || self.has_capture!=(self.routing.buffered.count!=0))return bindings::INVALID_RESOLVER~;
    if(self.has_capture)self.captured.validate()!;
}
fn bool? Resolver.cancel(&self)
{
    self.validate()!;bool pending=self.routing.cancel();
    if(self.has_capture){self.captured.release()!!;self.has_capture=false;}return pending;
}
fn void? Resolver.release(&self) {(void)self.cancel()!;*self={};}
// Large resolver state transfers directly between caller-owned addresses.
fn void? Resolver.take_into(&self,Resolver* destination)
{
    self.validate()!;
    if(!destination || destination==self || destination.routing.timeout_ms || destination.has_capture)return bindings::INVALID_RESOLVER~;
    *destination=*self;*self={};
}
fn void discard_stage(Resolver* candidate) @private
{if(candidate.has_capture)candidate.captured.release()!!;*candidate={};}
fn void? stage(Resolver* self,Resolver* candidate) @private
{
    self.validate()!;candidate.routing=self.routing;
    if(self.has_capture){candidate.captured=copy_map(&self.captured,false)!;candidate.has_capture=true;}
}
fn void? translate(bindings::Resolution* source,Keymap* map,Resolution* result) @private
{
    result.pending=source.pending;result.cancelled=result.cancelled || source.cancelled;
    foreach(delivery:source.storage[:source.count])
    {
        if(result.count==result.storage.len)return bindings::CAPACITY~;
        Delivery value={.kind=delivery.kind,.stroke=delivery.stroke,.repeat=delivery.repeat};
        if(delivery.kind==bindings::DeliveryKind.COMMAND)
        {
            uint slot=(uint)delivery.command.action;
            if(!slot || slot>bindings::LIMIT)return bindings::INVALID_MAP~;
            value.action=map.values[slot-1].clone()!;
            value.keys=delivery.command.keys;value.context=delivery.command.context;
            value.evidence=delivery.command.evidence;value.repeat=delivery.command.repeat;
        }
        result.storage[result.count++]=value;
    }
}
enum ResolveOperation @private { STEP, EXPIRE, FINISH }
fn bool same_contexts(bindings::ContextPath* saved,bindings::Context[] contexts) @private
{
    if(saved.count!=contexts.len)return false;
    foreach(i,context:contexts)if(saved.storage[i]!=context)return false;
    return true;
}
fn void? rematch(Resolver* candidate,Keymap* map,bindings::Context[] contexts,ulong now,bool push,Resolution* result) @private
{
    bindings::Sequence keys=candidate.routing.buffered;
    bindings::Evidence evidence=candidate.routing.evidence;
    ulong clock=candidate.routing.last_time;ulong deadline=candidate.routing.deadline;
    bool timed=candidate.routing.deadline_active;
    uint timeout=candidate.routing.timeout_ms;
    candidate.routing=bindings::resolver(timeout)!;
    foreach(i,stroke:keys.storage[:keys.count])
    {
        input::Event event={.kind=input::Kind.KEY_DOWN,.key=stroke.key,.modifiers=stroke.modifiers,
            .key_text=evidence.text[i],.key_ticket=evidence.tickets[i]};
        // Reconstruct without inventing elapsed time or overflowing a timer
        // merely while inspecting old input near the clock's upper bound.
        bindings::Resolution rebuilt=candidate.routing.step_event(&map.routing,event,contexts,0)!;
        translate(&rebuilt,map,result)!;
    }
    // A map edit cannot extend the pending input's existing timeout.
    candidate.routing.last_time=clock;candidate.routing.clock_started=true;
    if(candidate.routing.buffered.count)
    {
        if(timed){candidate.routing.deadline_active=true;candidate.routing.deadline=deadline;}
        else if(candidate.routing.deadline_active)
        {
            if(push && now>ulong::max-timeout)return bindings::DEADLINE_EXHAUSTED~;
            candidate.routing.last_time=now;candidate.routing.deadline=push ? now+timeout : now;
        }
    }
}
fn Resolution? resolve(Resolver* self,Keymap* map,input::Event event,bindings::Context[] contexts,ulong now,ResolveOperation operation,bool accepts_text=false) @private
{
    self.validate()!;map.validate()!;
    if(contexts.len>bindings::CONTEXT_LIMIT)return bindings::INVALID_BINDING~;
    foreach(context:contexts)if(!context)return bindings::INVALID_BINDING~;
    if(self.routing.clock_started && now<self.routing.last_time)return bindings::INVALID_CLOCK~;
    if(operation==ResolveOperation.STEP && (!event.valid() || event.kind!=input::Kind.KEY_DOWN ||
        event.key_text.mode==input::KeyTextMode.PREFER_CHARACTER || event.key_text.mode==input::KeyTextMode.REPLAY))return bindings::INVALID_BINDING~;
    // Freeze the map's owners before semantic clone callbacks can reenter code.
    Keymap* active=mem::new(Keymap);defer mem::free(active);*active=copy_map(map,false)!;
    defer active.release()!!;
    Resolver* candidate=mem::new(Resolver);defer {discard_stage(candidate);mem::free(candidate);}
    stage(self,candidate)!;
    self.busy=true;defer self.busy=false;
    Resolution result;defer catch result.release();
    if(candidate.has_capture && !same_contexts(&candidate.routing.contexts,contexts))
    {(void)candidate.cancel()!;result.cancelled=true;}
    bool changed=candidate.has_capture && !candidate.captured.same(active)!;
    bool due=candidate.routing.buffered.count && candidate.routing.deadline_active && now>=candidate.routing.deadline;
    // Timeout queries before the deadline and ignored auto-repeat leave input
    // pending; the actual push/flush performs its lookup in the current map.
    if(changed && !due && (operation==ResolveOperation.EXPIRE || (operation==ResolveOperation.STEP && event.repeat)))
    {
        candidate.routing.last_time=now;result.pending=true;
        if(self.has_capture)self.captured.release()!!;
        *self=*candidate;*candidate={};return result.take();
    }
    if(changed)rematch(candidate,active,contexts,now,operation==ResolveOperation.STEP,&result)!;
    bindings::Resolution legacy_result;
    switch(operation)
    {
        case ResolveOperation.STEP: legacy_result=candidate.routing.step_event(&active.routing,event,contexts,now,accepts_text)!;
        case ResolveOperation.EXPIRE: legacy_result=candidate.routing.expire(&active.routing,contexts,now)!;
        case ResolveOperation.FINISH: legacy_result=candidate.routing.finish(&active.routing,contexts,now)!;
    }
    translate(&legacy_result,active,&result)!;
    if(candidate.has_capture && (!candidate.routing.buffered.count || changed))
    {candidate.captured.release()!!;candidate.has_capture=false;}
    if(!candidate.has_capture && candidate.routing.buffered.count)
    {candidate.captured=copy_map(active,false)!;candidate.has_capture=true;}
    if(self.has_capture)self.captured.release()!!;
    *self=*candidate;*candidate={};return result.take();
}
fn Resolution? Resolver.step_event(&self,Keymap* map,input::Event event,bindings::Context[] contexts,ulong now,bool accepts_text=false)
{return resolve(self,map,event,contexts,now,ResolveOperation.STEP,accepts_text);}
fn Resolution? Resolver.step(&self,Keymap* map,bindings::Stroke stroke,bindings::Context[] contexts,ulong now,bool repeat=false)
{return self.step_event(map,{.kind=input::Kind.KEY_DOWN,.key=stroke.key,.modifiers=stroke.modifiers,.repeat=repeat},contexts,now);}
fn Resolution? Resolver.expire(&self,Keymap* map,bindings::Context[] contexts,ulong now)
{return resolve(self,map,{},contexts,now,ResolveOperation.EXPIRE);}
fn Resolution? Resolver.finish(&self,Keymap* map,bindings::Context[] contexts,ulong now)
{return resolve(self,map,{},contexts,now,ResolveOperation.FINISH);}
fn uint? Resolver.wait_ms(&self,ulong now) {self.validate()!;return self.routing.wait_ms(now);}
