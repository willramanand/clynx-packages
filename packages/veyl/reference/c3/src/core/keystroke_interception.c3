// Selected GPUI App.intercept_keystrokes / Window pre-dispatch behavior,
// Zed f0d896f2c18a543335eb155f729d36b624695591, Apache-2.0.
module gpui;
import ui::windows @public,input;
excuse { KEY_INTERCEPT_BUSY,STALE_KEY_INTERCEPT }
struct KeyInterceptFrame @private
{App* app;ui::windows::Context window;ui::windows::KeyControl control;ui::windows::KeystrokeSnapshot value;ulong serial;}
struct KeyInterceptToken @private {App* app;ulong identity,serial;}
alias KeyInterceptDeliver @private=fn void?(void* capture,App* app,KeyInterceptToken token);
fn bool has_key_interceptors(App* app) @private
{foreach(slot:app.observers)if(slot.state && slot.active && slot.kind==EffectKind.KEY_INTERCEPT)return true;return false;}
fn void? key_intercept_room(App* app) @private
{
    foreach(slot:app.observers)if(slot.state && slot.kind==EffectKind.KEY_INTERCEPT && slot.running)return KEY_INTERCEPT_BUSY~;
    if(key_reports(app).intercept_serial==ulong::max)return GENERATION_EXHAUSTED~;
}
fn KeyInterceptFrame*? key_intercept_frame(KeyInterceptToken token,Subscription observer) @private
{
    ObserverSlot* slot=subscription_slot(observer)!;
    if(observer.app!=token.app || token.identity!=token.app.identity || !slot.running || !slot.state || slot.kind!=EffectKind.KEY_INTERCEPT)return STALE_KEY_INTERCEPT~;
    if(!token.app.window_lifecycle || !token.app.window_lifecycle.keys)return STALE_KEY_INTERCEPT~;
    KeyInterceptFrame* frame=token.app.window_lifecycle.keys.intercept;
    if(!frame || frame.serial!=token.serial)return STALE_KEY_INTERCEPT~;
    (void)ui::windows::context_data(frame.window)!;return frame;
}
fn void? validate_intercept_control(ui::windows::KeyControl control) @private
{
    ObserverSlot* slot=subscription_slot(control.observer)!;
    if(!slot.running || !slot.state || slot.kind!=EffectKind.KEY_INTERCEPT || control.model.app || !control.observer.app.window_lifecycle || !control.observer.app.window_lifecycle.keys)return STALE_KEY_INTERCEPT~;
    KeyInterceptFrame* frame=control.observer.app.window_lifecycle.keys.intercept;
    (void)ui::windows::context_data(control.window)!;
    if(!frame || frame.control.step!=control.step || frame.window.serial!=control.window.serial ||
        !same_window_route(ui::windows::window_route(frame.window.handle),ui::windows::window_route(control.window.handle)))return STALE_KEY_INTERCEPT~;
}
fn void? dispatch_key_interceptors(KeyInterceptFrame* frame) @private
{
    App* app=frame.app;key_intercept_room(app)!;KeyReportState* state=key_reports(app);
    frame.serial=++state.intercept_serial;KeyInterceptFrame* previous=state.intercept;state.intercept=frame;defer state.intercept=previous;
    uint[LIMIT] order;ulong[LIMIT] generations;uint count;ulong cutoff=app.observer_order;
    foreach(i,slot:app.observers)
    {
        if(!slot.state || !slot.active || slot.kind!=EffectKind.KEY_INTERCEPT || slot.order>cutoff)continue;
        uint at=count;while(at && app.observers[order[at-1]].order>slot.order){order[at]=order[at-1];at--;}
        order[at]=(uint)i;generations[i]=slot.generation;count++;
    }
    foreach(index:order[:count])
    {
        if(ui::windows::context_data(frame.window)!.remove_requested)break;
        ObserverSlot* slot=&app.observers[index];if(!slot.state || !slot.active || slot.generation!=generations[index])continue;
        fault failure;slot.running=true;
        if(catch error=slot.intercept_deliver(slot.state,app,{app,app.identity,frame.serial}))failure=error;
        slot.running=false;if(!slot.active)cancel_slot(app,index);if(failure)return failure~;
    }
}

module gpui::key_intercept_values;
import gpui @public,ui::windows,input::bindings;
struct View {gpui::KeyInterceptToken token;gpui::Subscription observer;}
fn windows::KeystrokeInfo? View.info(self)=>gpui::key_intercept_frame(self.token,self.observer)!.value.info;
fn void? View.contexts(self,input::bindings::ScopePath* output)
{gpui::KeyInterceptFrame* frame=gpui::key_intercept_frame(self.token,self.observer)!;if(!output)return gpui::STALE_KEY_INTERCEPT~;*output=frame.value.contexts;}
fn void? View.snapshot(self,windows::KeystrokeSnapshot* output)
{gpui::KeyInterceptFrame* frame=gpui::key_intercept_frame(self.token,self.observer)!;if(!output)return gpui::STALE_KEY_INTERCEPT~;*output=frame.value;}

module gpui::key_intercept_capture <PayloadType>;
import gpui @public,gpui::key_intercept_values;
struct View {key_intercept_values::View event;}
fn PayloadType*? access(View value) @private
{
    (void)gpui::key_intercept_frame(value.event.token,value.event.observer)!;
    gpui::ObserverSlot* slot=gpui::subscription_slot(value.event.observer)!;
    if(!slot.payload || slot.value_type!=PayloadType)return gpui::STALE_KEY_INTERCEPT~;return slot.payload;
}
macro PayloadType? View.read(self)
{$assert !$defined(PayloadType.dispose):"Disposable interceptor capture requires clone_owned";return *access(self)!;}
macro PayloadType? View.clone_owned(self)
{$assert $defined(PayloadType.clone):"Interceptor capture requires explicit clone";return access(self)!.clone();}
macro void? View.set(self,PayloadType value)
{$assert !$defined(PayloadType.dispose):"Disposable interceptor capture requires owned admission";PayloadType* payload=access(self)!;if(self.event.token.app.global_mutating)return gpui::GLOBAL_BUSY~;*payload=value;}

module gpui::keystroke_interception <PayloadType>;
import gpui @public,gpui::key_intercept_capture,gpui::key_intercept_values,ui::windows;
alias CaptureView=key_intercept_capture::View{PayloadType};
alias Callback=fn void?(CaptureView capture,key_intercept_values::View event,windows::KeyControl control,gpui::App* app,windows::Context window);
struct Capture @private {PayloadType value;Callback callback;gpui::Subscription token;}
fn void drop_capture(void* state) @private
{Capture* capture=state;$if $defined(PayloadType.dispose):capture.value.dispose();$endif mem::free(capture);}
fn void? deliver(void* state,gpui::App* app,gpui::KeyInterceptToken token) @private
{
    Capture* capture=state;gpui::KeyInterceptFrame* frame=gpui::key_intercept_frame(token,capture.token)!;
    windows::KeyControl control=frame.control;control.observer=capture.token;key_intercept_values::View event={token,capture.token};
    capture.callback({event},event,control,app,frame.window)!;
}
fn gpui::Subscription? adopt(gpui::App* app,PayloadType* payload,Callback callback)
{
    gpui::observer_capture_source(app,payload)!;if(!callback)return gpui::INVALID_CALLBACK~;(void)gpui::observer_room(app,false)!;
    Capture* capture=mem::new(Capture);defer catch mem::free(capture);capture.value=*payload;capture.callback=callback;
    gpui::Subscription result=gpui::subscribe(app,{},{},capture,null,&drop_capture,false)!;capture.token=result;
    gpui::ObserverSlot* slot=&app.observers[result.slot-1];slot.kind=gpui::EffectKind.KEY_INTERCEPT;slot.intercept_deliver=&deliver;slot.payload=&capture.value;slot.value_type=PayloadType;
    *payload={};return result;
}
macro gpui::Subscription? intercept(gpui::App* app,PayloadType payload,Callback callback)
{$assert !$defined(PayloadType.dispose):"Disposable interceptor capture requires adopt or clone";return adopt(app,&payload,callback);}
macro gpui::Subscription? clone(gpui::App* app,PayloadType payload,Callback callback)
{
    $assert $defined(PayloadType.clone):"Interceptor capture clone requires explicit clone";
    PayloadType copy=payload.clone()!;bool admitted=false;$if $defined(PayloadType.dispose):defer if(!admitted)copy.dispose();$endif
    gpui::Subscription result=adopt(app,&copy,callback)!;admitted=true;return result;
}
