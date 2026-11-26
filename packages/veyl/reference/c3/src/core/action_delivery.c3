// Selected App action downcast/delivery and active Window clone contracts,
// Zed f0d896f2c18a543335eb155f729d36b624695591 app.rs:2751-2765,2942-2955,
// Apache-2.0. C3 callbacks borrow checked views; explicit clones own snapshots.
module gpui;
import ui::windows @public;
fn bool? App.has_global_typed_action(&self,typeid concrete)
{
    validate_app(self)!;if(concrete==void)return INVALID_CALLBACK~;
    foreach(slot:self.observers)
        if(slot.state && slot.active && slot.kind==EffectKind.APP_ACTION &&
            ((AppActionEntry*)slot.state).typed && ((AppActionEntry*)slot.state).concrete==concrete)return true;
    return false;
}
fn bool? App.dispatch_global_typed_action(&self,ActionOwner action)
{
    validate_app(self)!;if(self.global_mutating)return GLOBAL_BUSY~;
    if(app_action_running(self))return APP_ACTION_BUSY~;
    ActionType type=action.action_type()!;if(type.app!=self)return WRONG_APP~;
    ActionOwner pin=pin_action(action)!;defer pin.release()!!;
    AppActionFrame frame={.app=self,.typed=true,.concrete=type.concrete,.value=pin};
    return dispatch_app_actions(&frame);
}
fn void? App.dispatch_typed_action(&self,ActionOwner action)
{
    validate_app(self)!;if(self.global_mutating)return GLOBAL_BUSY~;
    ActionType type=action.action_type()!;if(type.app!=self)return WRONG_APP~;
    // Native provider callbacks may release a caller's owner. The private pin
    // protects this request while selection and the semantic clone run.
    ActionOwner pin=pin_action(action)!;defer pin.release()!!;
    ActiveWindow active=self.active_window()!;
    if(active.present){(void)active.window.dispatch_typed_action(pin)!;return;}
    (void)self.dispatch_global_typed_action(pin)!;
}
fn bool? App.is_typed_action_available(&self,typeid concrete)
{
    validate_app(self)!;if(concrete==void)return INVALID_CALLBACK~;
    ActiveWindow? query=self.active_window();
    if(catch ignored=query){}else
    {
        ActiveWindow active=query;
        if(active.present)
        {
            bool? available=active.window.is_typed_action_available(concrete);
            if(catch unavailable=available){}else if(available)return true;
        }
    }
    return self.has_global_typed_action(concrete);
}

module gpui::typed_app_action <PayloadType>;
import gpui @public,gpui::app_action_capture,gpui::app_action_values;
alias CaptureView=app_action_capture::View{PayloadType};
alias Callback=fn void?(CaptureView capture,gpui::ActionView action,app_action_values::View event,gpui::AppActionControl control,gpui::App* app);
struct Capture @private {gpui::AppActionEntry entry;PayloadType value;Callback callback;gpui::Subscription token;}
fn void drop_capture(void* state) @private
{Capture* capture=state;$if $defined(PayloadType.dispose):capture.value.dispose();$endif mem::free(capture);}
fn void? deliver(void* state,gpui::App* app,gpui::AppActionToken token) @private
{
    Capture* capture=state;gpui::AppActionFrame* frame=gpui::app_action_frame(token,capture.token)!;
    gpui::ActionView view=gpui::begin_action_view(frame.value)!;defer gpui::end_action_view(&view);
    app_action_values::View event={token,capture.token};
    capture.callback({event},view,event,{token,capture.token},app)!;
}
fn gpui::Subscription? adopt(gpui::App* app,typeid concrete,PayloadType* payload,Callback callback)
{
    gpui::observer_capture_source(app,payload)!;
    if(!callback || concrete==void)return gpui::INVALID_CALLBACK~;(void)gpui::observer_room(app,false)!;
    Capture* capture=mem::new(Capture);defer catch mem::free(capture);
    capture.entry={.deliver=&deliver,.typed=true,.concrete=concrete};capture.value=*payload;capture.callback=callback;
    gpui::Subscription result=gpui::subscribe(app,{},{},capture,null,&drop_capture,false)!;capture.token=result;
    gpui::ObserverSlot* slot=&app.observers[result.slot-1];slot.kind=gpui::EffectKind.APP_ACTION;slot.payload=&capture.value;slot.value_type=PayloadType;
    *payload={};return result;
}
macro gpui::Subscription? on_typed_action(gpui::App* app,typeid concrete,PayloadType payload,Callback callback)
{$assert !$defined(PayloadType.dispose):"Disposable action capture requires adopt";return adopt(app,concrete,&payload,callback);}
