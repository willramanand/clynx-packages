// Selected pending subscriber activation from GPUI subscription.rs/app.rs,
// f0d896f2c18a543335eb155f729d36b624695591, Zed Industries, Apache-2.0.
// Generation-stamped activation transport is bounded C3 code, not Rc/Arc.
module gpui;
excuse { STALE_SUBSCRIPTION }
struct ActivationPending @private { uint slot;ulong generation; }
enum SubscriptionPhase : uint { PENDING,ACTIVE,CANCELLED }
struct SubscriptionStatus { SubscriptionPhase phase;bool running; }
fn void? observer_capture_source(App* app,void* source) @private
{
    validate_app(app)!;if(app.global_mutating)return GLOBAL_BUSY~;
    if(!source)return INVALID_ENTITY_STATE~;
    foreach(slot : app.observers)if(slot.state && (source==slot.state || source==slot.payload))return INVALID_ENTITY_STATE~;
}
fn ObserverSlot*? subscription_slot(Subscription value) @private
{
    if(!value.app)return STALE_SUBSCRIPTION~;validate_app(value.app)!;
    if(value.app_identity!=value.app.identity || !value.slot || value.slot>LIMIT || !value.generation)return STALE_SUBSCRIPTION~;
    ObserverSlot* slot=&value.app.observers[value.slot-1];
    if(slot.generation!=value.generation)return STALE_SUBSCRIPTION~;return slot;
}
fn SubscriptionStatus? Subscription.status(self)
{
    ObserverSlot* slot=subscription_slot(self)!;
    return {slot.pending ? SubscriptionPhase.PENDING : slot.active ? SubscriptionPhase.ACTIVE : SubscriptionPhase.CANCELLED,slot.running};
}
fn Subscription Subscription.take(&self){Subscription result=*self;*self={};return result;}
fn void? Subscription.detach(&self){(void)subscription_slot(*self)!;*self={};}
fn void Subscription.dispose(&self){if(self.app)self.cancel()!!;}
// Teardown can release captures that pin child Stores/resources before App.close.
fn void? App.cancel_subscriptions(&self)
{
    validate_app(self)!;if(self.global_mutating)return GLOBAL_BUSY~;
    // Reject a fallible bulk cancellation before retiring any earlier capture.
    foreach (&slot : self.observers)
        if ((slot.active || slot.pending) && slot.cancel_prepare) slot.cancel_prepare(slot.state,self)!;
    for(uint i=0;i<LIMIT;i++)cancel_slot(self,i);
}
fn void*? window_observer_payload(Subscription token,ScopeToken context,typeid value_type) @private
{
    ScopeRecord* scope=validate_scope(context,true)!;
    if(token.app!=context.app)return WRONG_APP~;
    ObserverSlot* slot=subscription_slot(token)!;
    if(!slot.running || !slot.state || !slot.payload || slot.value_type!=value_type || !slot.target.equals(scope.entity))return STALE_CONTEXT~;
    return slot.payload;
}
fn uint? observer_room(App* app,bool pending=true) @private
{
    validate_app(app)!;if(app.global_mutating)return GLOBAL_BUSY~;
    if(pending)
    {
        effect_room(app)!;
        if(app.pending_activations_count>=EFFECT_LIMIT)return CAPACITY~;
    }
    if(app.observer_order==ulong::max)return GENERATION_EXHAUSTED~;
    bool exhausted=false;
    foreach(i,slot : app.observers)
    {
        if(slot.state)continue;
        if(slot.generation==ulong::max){exhausted=true;continue;}
        return (uint)i;
    }
    return exhausted ? GENERATION_EXHAUSTED~ : CAPACITY~;
}
fn void queue_observer_activation(App* app,uint slot,ulong generation) @private
{
    uint index=app.pending_activations_count++;
    app.pending_activations[index]={slot,generation};append_effect(app,EffectKind.ACTIVATE,index);
}
fn void activate_observer(App* app,ActivationPending pending) @private
{
    ObserverSlot* slot=&app.observers[pending.slot];
    if(slot.generation!=pending.generation || !slot.state || !slot.pending)return;
    slot.pending=false;slot.active=true;
}
