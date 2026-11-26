// Selected GPUI Context.observe_pending_input, context.rs/window.rs at Zed
// f0d896f2c18a543335eb155f729d36b624695591, Apache-2.0.
// Fixed-window copied snapshots at explicit App.flush; explicit C3 capture ownership.
module gpui::window_pending_observation <TargetType,PayloadType>;
import gpui @public,gpui::entity @public,gpui::lifecycle_values,ui::windows @public;
alias Target=entity::Entity{TargetType};alias WeakTarget=entity::WeakEntity{TargetType};
alias Context=entity::Context{TargetType};alias CaptureView=lifecycle_values::View{PayloadType};
alias Callback=fn void?(CaptureView capture,ui::windows::PendingInputChange change,Context target,ui::windows::Context window);
struct Capture @private {WeakTarget target;PayloadType value;Callback callback;ui::windows::VisualOrigin origin;gpui::Subscription token;}
fn void drop_capture(void* state) @private
{Capture* capture=state;$if $defined(PayloadType.dispose):capture.value.dispose();$endif mem::free(capture);}
fn void? deliver(void* state,gpui::App* app,gpui::WindowNotice notice) @private
{
    Capture* capture=state;Target target=capture.target.upgrade()!;defer target.release()!!;
    ui::windows::ObserverWindowScope window=ui::windows::enter_observer_window(app,target.id(app)!,capture.origin,true)!;
    if(!window.available)return;defer ui::windows::leave_observer_window(&window);
    Context context=entity::begin{TargetType}(target,app,true)!;defer entity::finish{TargetType}(&context)!!;
    capture.callback({capture.token,context.scope},{notice.pending.value,notice.serial},context,window.context)!;
}
fn gpui::Subscription? adopt(gpui::App* app,Target target,ui::windows::VisualOrigin origin,PayloadType* payload,Callback callback)
{
    gpui::observer_capture_source(app,payload)!;if(!callback)return gpui::INVALID_CALLBACK~;
    (void)gpui::observer_room(app,false)!;gpui::EntityId owner=target.id(app)!;
    if(origin.app()! != app)return gpui::WRONG_APP~;ui::windows::AnyWindowHandle window=origin.window_handle()!;
    gpui::PendingInputSource* source=gpui::bind_pending_input(app,window)!;
    defer catch gpui::pending_listener_cancelled(app,source.route);
    gpui::prepare_pending_subscription(source,app.now()!)!;
    Capture* capture=mem::new(Capture);defer catch mem::free(capture);
    capture.target=target.downgrade()!;capture.value=*payload;capture.callback=callback;capture.origin=origin;
    gpui::Subscription result=gpui::subscribe(app,{},owner,capture,null,&drop_capture,false)!;capture.token=result;
    gpui::ObserverSlot* slot=&app.observers[result.slot-1];slot.kind=gpui::EffectKind.WINDOW_LIFECYCLE;slot.window_deliver=&deliver;slot.payload=&capture.value;slot.value_type=PayloadType;
    slot.lifecycle_kind=gpui::WindowNoticeKind.PENDING_INPUT;slot.lifecycle_route=source.route;*payload={};return result;
}
macro gpui::Subscription? observe(gpui::App* app,Target target,ui::windows::VisualOrigin origin,PayloadType payload,Callback callback)
{$assert !$defined(PayloadType.dispose):"Disposable pending capture requires adopt or clone";return adopt(app,target,origin,&payload,callback);}
macro gpui::Subscription? clone(gpui::App* app,Target target,ui::windows::VisualOrigin origin,PayloadType payload,Callback callback)
{
    $assert $defined(PayloadType.clone):"Pending capture clone requires explicit clone";
    PayloadType copy=payload.clone()!;bool admitted=false;
    $if $defined(PayloadType.dispose):defer if(!admitted)copy.dispose();$endif
    gpui::Subscription result=adopt(app,target,origin,&copy,callback)!;admitted=true;return result;
}
