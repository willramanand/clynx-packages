// Selected App.on_action / Window global bubble behavior, Zed
// f0d896f2c18a543335eb155f729d36b624695591 app.rs/window.rs, Apache-2.0.
// Explicit App-owned typed captures and checked synchronous C3 controls.
module gpui;
import ui,ui::windows @public;
excuse { APP_ACTION_BUSY,STALE_APP_ACTION }
struct AppActionFrame @private
{App* app;ui::windows::Context window;ui::windows::KeyControl control;ui::Action action;ulong serial;}
struct AppActionToken @private {App* app;ulong identity,serial;}
alias AppActionDeliver @private=fn void?(void* capture,App* app,AppActionToken token);
struct AppActionEntry @private {AppActionDeliver deliver;ui::Action action;}
fn bool app_action_running(App* app) @private
{return app.window_lifecycle && app.window_lifecycle.keys && app.window_lifecycle.keys.action_frame!=null;}
fn void? app_action_room(App* app) @private
{if(app_action_running(app))return APP_ACTION_BUSY~;if(key_reports(app).action_serial==ulong::max)return GENERATION_EXHAUSTED~;}
fn AppActionFrame*? app_action_frame(AppActionToken token,Subscription observer) @private
{
    ObserverSlot* slot=subscription_slot(observer)!;
    if(observer.app!=token.app || token.identity!=token.app.identity || !slot.running || !slot.state || slot.kind!=EffectKind.APP_ACTION)return STALE_APP_ACTION~;
    AppActionFrame* frame=token.app.window_lifecycle && token.app.window_lifecycle.keys ? token.app.window_lifecycle.keys.action_frame : null;
    if(!frame || frame.serial!=token.serial || ((AppActionEntry*)slot.state).action!=frame.action)return STALE_APP_ACTION~;
    (void)ui::windows::context_data(frame.window)!;return frame;
}
fn void? validate_app_action_control(ui::windows::KeyControl control) @private
{
    ObserverSlot* slot=subscription_slot(control.observer)!;
    if(!slot.running || !slot.state || slot.kind!=EffectKind.APP_ACTION || control.model.app)return STALE_APP_ACTION~;
    App* app=control.observer.app;AppActionFrame* frame=app.window_lifecycle && app.window_lifecycle.keys ? app.window_lifecycle.keys.action_frame : null;
    (void)ui::windows::context_data(control.window)!;
    if(!frame || ((AppActionEntry*)slot.state).action!=frame.action || frame.control.step!=control.step || frame.window.serial!=control.window.serial ||
        !same_window_route(ui::windows::window_route(frame.window.handle),ui::windows::window_route(control.window.handle)))return STALE_APP_ACTION~;
}
fn bool? dispatch_app_actions(AppActionFrame* frame) @private
{
    App* app=frame.app;bool present;
    foreach(slot:app.observers)
    {if(slot.state && slot.active && slot.kind==EffectKind.APP_ACTION && ((AppActionEntry*)slot.state).action==frame.action){present=true;break;}}
    if(!present)return false;app_action_room(app)!;
    KeyReportState* state=key_reports(app);frame.serial=++state.action_serial;state.action_frame=frame;defer state.action_frame=null;
    uint[LIMIT] order;ulong[LIMIT] generations;uint count;ulong cutoff=app.observer_order;
    foreach(i,slot:app.observers)
    {
        if(!slot.state || !slot.active || slot.kind!=EffectKind.APP_ACTION || ((AppActionEntry*)slot.state).action!=frame.action || slot.order>cutoff)continue;
        uint at=count;while(at && app.observers[order[at-1]].order<slot.order){order[at]=order[at-1];at--;}
        order[at]=(uint)i;generations[i]=slot.generation;count++;
    }
    foreach(index:order[:count])
    {
        if(ui::windows::context_data(frame.window)!.remove_requested)break;
        ObserverSlot* slot=&app.observers[index];if(!slot.state || !slot.active || slot.generation!=generations[index])continue;
        ui::windows::Record* record=ui::windows::context_data(frame.window)!;
        record.key_dispatch.propagate=false;
        fault failure;slot.running=true;
        if(catch error=((AppActionEntry*)slot.state).deliver(slot.state,app,{app,app.identity,frame.serial}))failure=error;
        slot.running=false;if(!slot.active)cancel_slot(app,index);if(failure)return failure~;
        if(!record.key_dispatch.propagate)return true;
    }
    return false;
}

module gpui::app_action_values;
import gpui @public,ui;
struct View {gpui::AppActionToken token;gpui::Subscription observer;}
fn ui::Action? View.action(self)=>gpui::app_action_frame(self.token,self.observer)!.action;

module gpui::app_action_capture <PayloadType>;
import gpui @public,gpui::app_action_values;
struct View {app_action_values::View event;}
fn PayloadType*? access(View value) @private
{
    (void)gpui::app_action_frame(value.event.token,value.event.observer)!;
    gpui::ObserverSlot* slot=gpui::subscription_slot(value.event.observer)!;
    if(!slot.payload || slot.value_type!=PayloadType)return gpui::STALE_APP_ACTION~;return slot.payload;
}
macro PayloadType? View.read(self)
{$assert !$defined(PayloadType.dispose):"Disposable App action capture requires clone_owned";return *access(self)!;}
macro PayloadType? View.clone_owned(self)
{$assert $defined(PayloadType.clone):"App action capture requires explicit clone";return access(self)!.clone();}
macro void? View.set(self,PayloadType value)
{$assert !$defined(PayloadType.dispose):"Disposable App action capture requires owned admission";PayloadType* payload=access(self)!;if(self.event.token.app.global_mutating)return gpui::GLOBAL_BUSY~;*payload=value;}

module gpui::app_action <PayloadType>;
import gpui @public,gpui::app_action_capture,gpui::app_action_values,ui,ui::windows;
alias CaptureView=app_action_capture::View{PayloadType};
alias Callback=fn void?(CaptureView capture,app_action_values::View event,windows::KeyControl control,gpui::App* app,windows::Context window);
// Prefix metadata belongs to the owned capture, keeping ObserverSlot/App bounded.
struct Capture @private {gpui::AppActionEntry entry;PayloadType value;Callback callback;gpui::Subscription token;}
fn void drop_capture(void* state) @private
{Capture* capture=state;$if $defined(PayloadType.dispose):capture.value.dispose();$endif mem::free(capture);}
fn void? deliver(void* state,gpui::App* app,gpui::AppActionToken token) @private
{
    Capture* capture=state;gpui::AppActionFrame* frame=gpui::app_action_frame(token,capture.token)!;
    windows::KeyControl control=frame.control;control.observer=capture.token;app_action_values::View event={token,capture.token};
    capture.callback({event},event,control,app,frame.window)!;
}
fn gpui::Subscription? adopt(gpui::App* app,ui::Action action,PayloadType* payload,Callback callback)
{
    gpui::observer_capture_source(app,payload)!;if(!callback || !action)return gpui::INVALID_CALLBACK~;(void)gpui::observer_room(app,false)!;
    Capture* capture=mem::new(Capture);defer catch mem::free(capture);capture.entry={&deliver,action};capture.value=*payload;capture.callback=callback;
    gpui::Subscription result=gpui::subscribe(app,{},{},capture,null,&drop_capture,false)!;capture.token=result;
    gpui::ObserverSlot* slot=&app.observers[result.slot-1];slot.kind=gpui::EffectKind.APP_ACTION;slot.payload=&capture.value;slot.value_type=PayloadType;
    *payload={};return result;
}
macro gpui::Subscription? on_action(gpui::App* app,ui::Action action,PayloadType payload,Callback callback)
{$assert !$defined(PayloadType.dispose):"Disposable App action capture requires adopt or clone";return adopt(app,action,&payload,callback);}
macro gpui::Subscription? clone(gpui::App* app,ui::Action action,PayloadType payload,Callback callback)
{
    $assert $defined(PayloadType.clone):"App action capture clone requires explicit clone";
    PayloadType copy=payload.clone()!;bool admitted=false;$if $defined(PayloadType.dispose):defer if(!admitted)copy.dispose();$endif
    gpui::Subscription result=adopt(app,action,&copy,callback)!;admitted=true;return result;
}
