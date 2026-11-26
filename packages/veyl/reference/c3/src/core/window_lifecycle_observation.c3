// Source immediate bounds/activation registrations; copied notices run at the
// next explicit App.flush after retained/Host mutation scopes exit.
module gpui::window_lifecycle_observation <TargetType,PayloadType>;
import gpui @public,gpui::entity @public,gpui::lifecycle_values,ui::windows @public;
alias Target=entity::Entity{TargetType};alias WeakTarget=entity::WeakEntity{TargetType};alias Context=entity::Context{TargetType};alias CaptureView=lifecycle_values::View{PayloadType};
alias Callback=fn void?(CaptureView capture,ui::windows::LifecycleChange change,Context target,ui::windows::Context window);
struct Capture @private {WeakTarget target;PayloadType value;Callback callback;ui::windows::VisualOrigin origin;gpui::Subscription token;}
fn void drop_capture(void* state) @private
{Capture* capture=state;$if $defined(PayloadType.dispose):capture.value.dispose();$endif mem::free(capture);}
fn void? deliver(void* state,gpui::App* app,gpui::WindowNotice notice) @private
{
    Capture* capture=state;Target target=capture.target.upgrade()!;defer target.release()!!;
    ui::windows::ObserverWindowScope window=ui::windows::enter_observer_window(app,target.id(app)!,capture.origin,true)!;
    if(!window.available)return;defer ui::windows::leave_observer_window(&window);
    Context context=entity::begin{TargetType}(target,app,true)!;defer entity::finish{TargetType}(&context)!!;
    capture.callback({capture.token,context.scope},ui::windows::lifecycle_change(notice),context,window.context)!;
}
fn gpui::Subscription? adopt_kind(gpui::App* app,Target target,ui::windows::VisualOrigin origin,PayloadType* payload,Callback callback,gpui::WindowNoticeKind kind) @private
{
    gpui::observer_capture_source(app,payload)!;if(!callback)return gpui::INVALID_CALLBACK~;
    (void)gpui::observer_room(app,false)!;gpui::EntityId owner=target.id(app)!;
    if(origin.app()! != app)return gpui::WRONG_APP~;ui::windows::AnyWindowHandle window=origin.window_handle()!;
    (void)gpui::lifecycle_state(app);
    Capture* capture=mem::new(Capture);defer catch mem::free(capture);
    capture.target=target.downgrade()!;capture.value=*payload;capture.callback=callback;capture.origin=origin;
    gpui::Subscription result=gpui::subscribe(app,{},owner,capture,null,&drop_capture,false)!;capture.token=result;
    gpui::ObserverSlot* slot=&app.observers[result.slot-1];slot.kind=gpui::EffectKind.WINDOW_LIFECYCLE;slot.window_deliver=&deliver;slot.payload=&capture.value;slot.value_type=PayloadType;
    slot.lifecycle_kind=kind;slot.lifecycle_route=ui::windows::window_route(window);*payload={};return result;
}
fn gpui::Subscription? adopt_bounds(gpui::App* app,Target target,ui::windows::VisualOrigin origin,PayloadType* payload,Callback callback)=>adopt_kind(app,target,origin,payload,callback,gpui::WindowNoticeKind.BOUNDS);
fn gpui::Subscription? adopt_activation(gpui::App* app,Target target,ui::windows::VisualOrigin origin,PayloadType* payload,Callback callback)=>adopt_kind(app,target,origin,payload,callback,gpui::WindowNoticeKind.ACTIVATION);
macro gpui::Subscription? observe_bounds(gpui::App* app,Target target,ui::windows::VisualOrigin origin,PayloadType payload,Callback callback)
{$assert !$defined(PayloadType.dispose) : "Disposable lifecycle capture requires adopt or clone";return adopt_bounds(app,target,origin,&payload,callback);}
macro gpui::Subscription? observe_activation(gpui::App* app,Target target,ui::windows::VisualOrigin origin,PayloadType payload,Callback callback)
{$assert !$defined(PayloadType.dispose) : "Disposable lifecycle capture requires adopt or clone";return adopt_activation(app,target,origin,&payload,callback);}
macro gpui::Subscription? clone_bounds(gpui::App* app,Target target,ui::windows::VisualOrigin origin,PayloadType payload,Callback callback)
{
    $assert $defined(PayloadType.clone) : "Lifecycle capture clone requires explicit clone";
    PayloadType copy=payload.clone()!;bool admitted=false;$if $defined(PayloadType.dispose):defer if(!admitted)copy.dispose();$endif
    gpui::Subscription result=adopt_bounds(app,target,origin,&copy,callback)!;admitted=true;return result;
}
macro gpui::Subscription? clone_activation(gpui::App* app,Target target,ui::windows::VisualOrigin origin,PayloadType payload,Callback callback)
{
    $assert $defined(PayloadType.clone) : "Lifecycle capture clone requires explicit clone";
    PayloadType copy=payload.clone()!;bool admitted=false;$if $defined(PayloadType.dispose):defer if(!admitted)copy.dispose();$endif
    gpui::Subscription result=adopt_activation(app,target,origin,&copy,callback)!;admitted=true;return result;
}
