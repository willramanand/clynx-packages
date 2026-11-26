// GPUI App.observe_keystrokes, Zed f0d896f2c18a543335eb155f729d36b624695591,
// Apache-2.0. Explicit App-owned C3 capture without an artificial entity owner.
module gpui::app_keystroke_observation <PayloadType>;
import gpui @public,gpui::app_keystroke_capture,gpui::keystroke_values,ui::windows @public;
alias CaptureView=app_keystroke_capture::View{PayloadType};
alias Callback=fn void?(CaptureView capture,keystroke_values::AppView report,gpui::App* app,windows::Context window);
struct Capture @private {PayloadType value;Callback callback;gpui::Subscription token;}
fn void drop_capture(void* state) @private
{Capture* capture=state;$if $defined(PayloadType.dispose):capture.value.dispose();$endif mem::free(capture);}
fn void? deliver(void* state,gpui::App* app,gpui::KeyReportToken token) @private
{
    gpui::KeyReportPacket* packet=gpui::key_report_packet(token)!;
    windows::AnyWindowHandle handle=windows::current_window_target(app,packet.route);if(!handle.registry)return;
    windows::Context window=windows::begin_context(handle,app)!;defer windows::end_context(window);
    Capture* capture=state;keystroke_values::AppView report={token,capture.token};
    capture.callback({report},report,app,window)!;
}
fn gpui::Subscription? adopt(gpui::App* app,PayloadType* payload,Callback callback)
{
    gpui::observer_capture_source(app,payload)!;if(!callback)return gpui::INVALID_CALLBACK~;
    (void)gpui::observer_room(app,false)!;
    gpui::prepare_key_report_registration(app)!;defer catch gpui::cancel_key_report_registration(app);
    Capture* capture=mem::new(Capture);defer catch mem::free(capture);capture.value=*payload;capture.callback=callback;
    gpui::Subscription result=gpui::subscribe(app,{},{},capture,null,&drop_capture,false)!;capture.token=result;
    gpui::ObserverSlot* slot=&app.observers[result.slot-1];slot.kind=gpui::EffectKind.KEYSTROKE;slot.key_deliver=&deliver;slot.payload=&capture.value;slot.value_type=PayloadType;
    *payload={};return result;
}
macro gpui::Subscription? observe(gpui::App* app,PayloadType payload,Callback callback)
{$assert !$defined(PayloadType.dispose):"Disposable App keystroke capture requires adopt or clone";return adopt(app,&payload,callback);}
macro gpui::Subscription? clone(gpui::App* app,PayloadType payload,Callback callback)
{
    $assert $defined(PayloadType.clone):"App keystroke capture clone requires explicit clone";
    PayloadType copy=payload.clone()!;bool admitted=false;$if $defined(PayloadType.dispose):defer if(!admitted)copy.dispose();$endif
    gpui::Subscription result=adopt(app,&copy,callback)!;admitted=true;return result;
}
