// App.observe_release(_in), Window.observe_release and Context.on_release_in.
// Source listeners activate immediately; pre-reserved actual dying state is
// delivered at App.flush after identity retirement, before explicit state drop.
module gpui::release_observation <SourceType,PayloadType>;
import gpui @public,gpui::entity @public,gpui::released_values,gpui::lifecycle_values,ui::windows @public;
alias Source=entity::Entity{SourceType};alias Released=released_values::View{SourceType};alias CaptureView=lifecycle_values::View{PayloadType};
alias Callback=fn void?(CaptureView capture,Released released,gpui::App* app);
alias WindowCallback=fn void?(CaptureView capture,Released released,ui::windows::Context window);
struct Box @private {SourceType value;bool present;}
struct Capture @private
{PayloadType value;Callback callback;WindowCallback window_callback;ui::windows::VisualOrigin origin;gpui::Subscription token;}
fn void adopt_dying(void* state,void* source) @private
{Box* box=state;SourceType* value=source;box.value=*value;*value={};box.present=true;}
fn void drop_dying(void* state) @private
{
    Box* box=state;
    $if $defined(SourceType.dispose):if(box.present)box.value.dispose();$endif
    mem::free(box);
}
fn void drop_capture(void* state) @private
{Capture* capture=state;$if $defined(PayloadType.dispose):capture.value.dispose();$endif mem::free(capture);}
fn void? deliver(void* state,gpui::App* app,gpui::ScopeToken dying) @private
{
    Capture* capture=state;
    if(capture.callback){capture.callback({capture.token,dying},{dying},app)!;return;}
    ui::windows::ObserverWindowScope window=ui::windows::enter_observer_window(app,dying.app.scopes[dying.slot-1].entity,capture.origin,true)!;
    if(!window.available)return;defer ui::windows::leave_observer_window(&window);
    capture.window_callback({capture.token,dying},{dying},window.context)!;
}
fn gpui::Subscription? register(gpui::App* app,Source source,ui::windows::VisualOrigin origin,PayloadType* payload,Callback callback,WindowCallback window_callback) @private
{
    gpui::observer_capture_source(app,payload)!;
    if(!callback && !window_callback)return gpui::INVALID_CALLBACK~;
    (void)gpui::observer_room(app,false)!;gpui::EntityId id=source.id(app)!;
    if(window_callback){if(origin.app()! != app)return gpui::WRONG_APP~;(void)origin.window_handle()!;}
    gpui::ReleaseAdmission admission=gpui::reserve_release_subject(app,id,SourceType)!;defer gpui::cancel_release_admission(&admission);
    Box* box=admission.fresh ? mem::new(Box) : null;defer catch mem::free(box);
    Capture* capture=mem::new(Capture);defer catch mem::free(capture);
    capture.value=*payload;capture.callback=callback;capture.window_callback=window_callback;capture.origin=origin;
    gpui::Subscription result=gpui::subscribe(app,id,{},capture,null,&drop_capture,false)!;capture.token=result;
    gpui::ObserverSlot* slot=&app.observers[result.slot-1];slot.kind=gpui::EffectKind.RELEASED;slot.release_deliver=&deliver;slot.payload=&capture.value;slot.value_type=PayloadType;
    gpui::commit_release_admission(&admission,box,box ? &box.value : null,box ? &box.present : null,&adopt_dying,&drop_dying);
    *payload={};return result;
}
fn gpui::Subscription? adopt(gpui::App* app,Source source,PayloadType* payload,Callback callback)=>register(app,source,{},payload,callback,null);
fn gpui::Subscription? adopt_in(gpui::App* app,Source source,ui::windows::VisualOrigin origin,PayloadType* payload,WindowCallback callback)=>register(app,source,origin,payload,null,callback);
macro gpui::Subscription? observe(gpui::App* app,Source source,PayloadType payload,Callback callback)
{$assert !$defined(PayloadType.dispose) : "Disposable release capture requires adopt or clone_owned";return adopt(app,source,&payload,callback);}
macro gpui::Subscription? observe_in(gpui::App* app,Source source,ui::windows::VisualOrigin origin,PayloadType payload,WindowCallback callback)
{$assert !$defined(PayloadType.dispose) : "Disposable release capture requires adopt_in or clone_in";return adopt_in(app,source,origin,&payload,callback);}
macro gpui::Subscription? on_release_in(gpui::App* app,Source source,ui::windows::VisualOrigin origin,PayloadType payload,WindowCallback callback)
{return observe_in(app,source,origin,payload,callback);}
macro gpui::Subscription? clone_owned(gpui::App* app,Source source,PayloadType payload,Callback callback)
{
    $assert $defined(PayloadType.clone) : "Release capture cloning requires explicit clone";
    PayloadType copy=payload.clone()!;bool admitted=false;
    $if $defined(PayloadType.dispose):defer if(!admitted)copy.dispose();$endif
    gpui::Subscription result=adopt(app,source,&copy,callback)!;admitted=true;return result;
}
macro gpui::Subscription? clone_in(gpui::App* app,Source source,ui::windows::VisualOrigin origin,PayloadType payload,WindowCallback callback)
{
    $assert $defined(PayloadType.clone) : "Release capture cloning requires explicit clone";
    PayloadType copy=payload.clone()!;bool admitted=false;
    $if $defined(PayloadType.dispose):defer if(!admitted)copy.dispose();$endif
    gpui::Subscription result=adopt_in(app,source,origin,&copy,callback)!;admitted=true;return result;
}
