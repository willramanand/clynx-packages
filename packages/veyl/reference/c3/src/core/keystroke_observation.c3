// App-global post-resolution observations. No registration Window is captured.
// Pinned GPUI app.rs/context.rs at Zed f0d896f2c18a543335eb155f729d36b624695591, Apache-2.0.
module gpui::keystroke_observation <TargetType,PayloadType>;
import gpui @public,gpui::entity @public,gpui::lifecycle_values,gpui::keystroke_values,ui::windows @public;
alias Target=entity::Entity{TargetType};alias WeakTarget=entity::WeakEntity{TargetType};alias Context=entity::Context{TargetType};
alias CaptureView=lifecycle_values::View{PayloadType};
alias Callback=fn void?(CaptureView capture,keystroke_values::View report,Context target,windows::Context window);
struct Capture @private {WeakTarget target;PayloadType value;Callback callback;gpui::Subscription token;}
fn void drop_capture(void* state) @private
{Capture* capture=state;$if $defined(PayloadType.dispose):capture.value.dispose();$endif mem::free(capture);}
fn void? deliver(void* state,gpui::App* app,gpui::KeyReportToken token) @private
{
    gpui::KeyReportPacket* packet=gpui::key_report_packet(token)!;
    windows::AnyWindowHandle handle=windows::current_window_target(app,packet.route);if(!handle.registry)return;
    Capture* capture=state;Target target=capture.target.upgrade()!;defer target.release()!!;
    windows::Context window=windows::begin_context(handle,app)!;defer windows::end_context(window);
    Context model=entity::begin{TargetType}(target,app,true)!;defer entity::finish{TargetType}(&model)!!;
    capture.callback({capture.token,model.scope},{token,model.scope,capture.token},model,window)!;
}
fn gpui::Subscription? adopt(gpui::App* app,Target target,PayloadType* payload,Callback callback)
{
    gpui::observer_capture_source(app,payload)!;if(!callback)return gpui::INVALID_CALLBACK~;
    (void)gpui::observer_room(app,false)!;gpui::EntityId owner=target.id(app)!;WeakTarget weak=target.downgrade()!;
    gpui::prepare_key_report_registration(app)!;defer catch gpui::cancel_key_report_registration(app);
    Capture* capture=mem::new(Capture);defer catch mem::free(capture);capture.target=weak;capture.value=*payload;capture.callback=callback;
    gpui::Subscription result=gpui::subscribe(app,{},owner,capture,null,&drop_capture,false)!;capture.token=result;
    gpui::ObserverSlot* slot=&app.observers[result.slot-1];slot.kind=gpui::EffectKind.KEYSTROKE;slot.key_deliver=&deliver;slot.payload=&capture.value;slot.value_type=PayloadType;
    *payload={};return result;
}
macro gpui::Subscription? observe(gpui::App* app,Target target,PayloadType payload,Callback callback)
{$assert !$defined(PayloadType.dispose):"Disposable keystroke capture requires adopt or clone";return adopt(app,target,&payload,callback);}
macro gpui::Subscription? clone(gpui::App* app,Target target,PayloadType payload,Callback callback)
{
    $assert $defined(PayloadType.clone):"Keystroke capture clone requires explicit clone";
    PayloadType copy=payload.clone()!;bool admitted=false;$if $defined(PayloadType.dispose):defer if(!admitted)copy.dispose();$endif
    gpui::Subscription result=adopt(app,target,&copy,callback)!;admitted=true;return result;
}
