// Selected Window dispatch_action / committed capture+bubble contracts, Zed
// f0d896f2c18a543335eb155f729d36b624695591 window.rs, Apache-2.0.
// Explicit owned C3 callback bridge; assignment never retains captures.
module ui::windows;
import gpui @public,ui,ui::elements @public;
excuse {MISSING_ACTION_CONSUMER,ACTION_CONSUMER_BUSY,STALE_ACTION_BINDING,STALE_ACTION_CONTROL}
struct ActionBinding {AnyWindowHandle window;ulong generation;bool typed;}
struct ActionControl {Context window;gpui::ScopeToken model;ulong serial;}
alias ActionDeliver @private=fn void?(void* state,Context window,elements::ActionEntry entry,ActionControl control);
alias ActionDrop @private=fn void(void* state);
struct ActionConsumer @private {ActionDeliver deliver;ActionDrop drop;void* payload;typeid payload_type;ulong generation;bool running,retired;bool typed;}
struct ActionDispatchState @private {ActionConsumer* consumer;gpui::ScopeToken model;ulong serial;bool propagate;gpui::ActionOwner action;}
fn void retire_action_consumer(Record* record,bool typed=false) @private
{
    ActionConsumer* consumer=typed ? record.typed_action_consumer : record.action_consumer;if(!consumer)return;
    if(typed){record.typed_action_consumer=null;}else{record.action_consumer=null;}consumer.retired=true;
    if(!consumer.running)consumer.drop(consumer);
}
fn void? ActionBinding.cancel(&self)
{
    if(!self.window.registry)return;
    Record* record=access(self.window)!;
    ActionConsumer* consumer=self.typed ? record.typed_action_consumer : record.action_consumer;
    if(!consumer || consumer.generation!=self.generation)return STALE_ACTION_BINDING~;
    retire_action_consumer(record,self.typed);*self={};
}
fn ActionDispatchState*? action_control(ActionControl control) @private
{
    Record* record=context_data(control.window)!;ActionDispatchState* state=record.action_dispatch;
    if(!state || state.serial!=control.serial || !state.consumer.running)return STALE_ACTION_CONTROL~;
    gpui::ScopeRecord* scope=gpui::validate_scope(control.model,true)!;
    if(state.model.app!=control.model.app || state.model.app_identity!=control.model.app_identity || state.model.slot!=control.model.slot || state.model.generation!=control.model.generation || !scope.writing)return STALE_ACTION_CONTROL~;
    return state;
}
fn void? ActionControl.propagate(self){action_control(self)!.propagate=true;}
fn void? ActionControl.stop_propagation(self){action_control(self)!.propagate=false;}
fn bool? deliver_element_action(Context window,elements::ActionEntry entry,gpui::ActionOwner action={}) @private
{
    Record* record=context_data(window)!;ActionConsumer* consumer=entry.typed ? record.typed_action_consumer : record.action_consumer;
    if(!consumer || consumer.typed!=entry.typed)return MISSING_ACTION_CONSUMER~;
    if(record.action_dispatch || consumer.running)return ACTION_CONSUMER_BUSY~;
    if(record.action_serial==ulong::max)return gpui::GENERATION_EXHAUSTED~;
    ActionDispatchState state={.consumer=consumer,.action=action,.serial=++record.action_serial,.propagate=entry.phase==elements::ActionPhase.CAPTURE};
    record.action_dispatch=&state;consumer.running=true;
    defer {record.action_dispatch=null;consumer.running=false;if(consumer.retired)consumer.drop(consumer);}
    consumer.deliver(consumer,window,entry,{window,{},state.serial})!;
    return state.propagate;
}
fn bool app_has_action(gpui::App* app,ui::Action action) @private
{
    foreach(slot:app.observers)if(slot.state && slot.active && slot.kind==gpui::EffectKind.APP_ACTION && !((gpui::AppActionEntry*)slot.state).typed && ((gpui::AppActionEntry*)slot.state).action==action)return true;
    return false;
}
fn elements::ElementId captured_action_origin(Record* record,gpui::WeakFocusHandle weak) @private
{
    elements::ElementId origin;
    if(weak.app && gpui::focus_weak_alive(weak))origin=elements::focus_binding(record.tree.state,weak);
    return origin.slot?origin:record.tree.state.action_root;
}
fn bool? action_available(Context window,ui::Action action,gpui::WeakFocusHandle weak) @private
{
    Record* record=context_data(window)!;
    elements::ActionRoute route=record.tree.action_route(action,captured_action_origin(record,weak))!;
    return route.count!=0 || app_has_action(window.handle.registry.app,action);
}
fn bool? Context.is_action_available(self,ui::Action action)
{return action_available(self,action,context_data(self)!.tree.state.logical_focus);}
fn bool? Context.is_action_available_in(self,ui::Action action,gpui::FocusHandle focus)
{(void)context_data(self)!;if(focus.app!=self.handle.registry.app)return gpui::WRONG_APP~;return action_available(self,action,focus.downgrade()!);}
fn bool? AnyWindowHandle.is_action_available(self,ui::Action action)
{Context window=begin_context(self)!;defer end_context(window);return window.is_action_available(action);}
fn bool? AnyWindowHandle.is_action_available_in(self,ui::Action action,gpui::FocusHandle focus)
{Context window=begin_context(self)!;defer end_context(window);return window.is_action_available_in(action,focus);}
