// Typed weak entity focus listeners following pinned GPUI Context on_focus,
// on_blur, on_focus_in/out/lost. Disposable captures require explicit transfer.
// App and Window registry headers must outlive copied Subscription/VisualOrigin
// wrappers. Watches and target entities are nonretaining. Callback faults are
// postcommit and leave persistent subscriptions active unless explicitly cancelled.
module gpui::focus_observation <TargetType,PayloadType>;
import gpui @public,gpui::entity @public,gpui::lifecycle_values,ui::windows @public;
alias Target=entity::Entity{TargetType};alias WeakTarget=entity::WeakEntity{TargetType};alias Context=entity::Context{TargetType};alias CaptureView=lifecycle_values::View{PayloadType};
alias Callback=fn void?(CaptureView capture,gpui::FocusChange change,Context target,ui::windows::Context window);
struct Capture @private {WeakTarget target;PayloadType value;Callback callback;ui::windows::VisualOrigin origin;gpui::Subscription token;}
fn void drop_capture(void* state) @private {Capture* capture=state;$if $defined(PayloadType.dispose):capture.value.dispose();$endif mem::free(capture);}
fn void? deliver(void* state,gpui::App* app,gpui::FocusChange change) @private
{
    Capture* capture=state;Target target=capture.target.upgrade()!;defer target.release()!!;
    ui::windows::ObserverWindowScope window=ui::windows::enter_observer_window(app,target.id(app)!,capture.origin,true)!;
    if(!window.available)return;defer ui::windows::leave_observer_window(&window);
    Context context=entity::begin{TargetType}(target,app,true)!;defer entity::finish{TargetType}(&context)!!;
    capture.callback({capture.token,context.scope},change,context,window.context)!;
}
fn gpui::Subscription? adopt(gpui::App* app,Target target,ui::windows::VisualOrigin origin,gpui::FocusChangeKind kind,gpui::FocusHandle watch,PayloadType* payload,Callback callback)
{
    gpui::observer_capture_source(app,payload)!;if(!callback||(uint)kind>(uint)gpui::FocusChangeKind.LOST)return gpui::INVALID_CALLBACK~;
    (void)gpui::observer_room(app)!;gpui::EntityId owner=target.id(app)!;
    if(origin.app()! != app)return gpui::WRONG_APP~;ui::windows::AnyWindowHandle window=origin.window_handle()!;
    gpui::WeakFocusHandle weak;
    if(kind!=gpui::FocusChangeKind.LOST){weak=watch.downgrade()!;if(weak.app!=app)return gpui::WRONG_APP~;}
    Capture* capture=mem::new(Capture);defer catch mem::free(capture);
    capture.target=target.downgrade()!;capture.value=*payload;capture.callback=callback;capture.origin=origin;
    gpui::Subscription result=gpui::subscribe(app,{},owner,capture,null,&drop_capture)!;capture.token=result;
    gpui::ObserverSlot* slot=&app.observers[result.slot-1];slot.kind=gpui::EffectKind.WINDOW_FOCUS;slot.focus_deliver=&deliver;slot.payload=&capture.value;slot.value_type=PayloadType;
    slot.focus_kind=kind;slot.focus_watch=weak;slot.lifecycle_route=ui::windows::window_route(window);*payload={};return result;
}
macro gpui::Subscription? observe(gpui::App* app,Target target,ui::windows::VisualOrigin origin,gpui::FocusChangeKind kind,gpui::FocusHandle watch,PayloadType payload,Callback callback)
{$assert !$defined(PayloadType.dispose):"Disposable focus capture requires adopt or clone";return adopt(app,target,origin,kind,watch,&payload,callback);}
macro gpui::Subscription? clone_owned(gpui::App* app,Target target,ui::windows::VisualOrigin origin,gpui::FocusChangeKind kind,gpui::FocusHandle watch,PayloadType payload,Callback callback)
{
    $assert $defined(PayloadType.clone):"Focus capture clone requires explicit clone";
    PayloadType copy=payload.clone()!;bool admitted=false;$if $defined(PayloadType.dispose):defer if(!admitted)copy.dispose();$endif
    gpui::Subscription result=adopt(app,target,origin,kind,watch,&copy,callback)!;admitted=true;return result;
}

macro gpui::Subscription? on_focus(gpui::App* app,Target target,ui::windows::VisualOrigin origin,gpui::FocusHandle watch,PayloadType payload,Callback callback)
{return observe(app,target,origin,gpui::FocusChangeKind.FOCUS,watch,payload,callback);}

macro gpui::Subscription? on_blur(gpui::App* app,Target target,ui::windows::VisualOrigin origin,gpui::FocusHandle watch,PayloadType payload,Callback callback)
{return observe(app,target,origin,gpui::FocusChangeKind.BLUR,watch,payload,callback);}

macro gpui::Subscription? on_focus_in(gpui::App* app,Target target,ui::windows::VisualOrigin origin,gpui::FocusHandle watch,PayloadType payload,Callback callback)
{return observe(app,target,origin,gpui::FocusChangeKind.IN,watch,payload,callback);}

macro gpui::Subscription? on_focus_out(gpui::App* app,Target target,ui::windows::VisualOrigin origin,gpui::FocusHandle watch,PayloadType payload,Callback callback)
{return observe(app,target,origin,gpui::FocusChangeKind.OUT,watch,payload,callback);}

macro gpui::Subscription? on_focus_lost(gpui::App* app,Target target,ui::windows::VisualOrigin origin,PayloadType payload,Callback callback)
{return observe(app,target,origin,gpui::FocusChangeKind.LOST,{},payload,callback);}
