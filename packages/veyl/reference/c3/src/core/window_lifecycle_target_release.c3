module gpui::window_release_observation <SourceType,TargetType,PayloadType>;
import gpui @public,gpui::entity @public,gpui::release_observation @public,gpui::released_values,gpui::lifecycle_values,ui::windows @public;
alias Source=entity::Entity{SourceType};alias Target=entity::Entity{TargetType};alias WeakTarget=entity::WeakEntity{TargetType};alias Context=entity::Context{TargetType};
alias Released=released_values::View{SourceType};alias CaptureView=lifecycle_values::View{PayloadType};
alias Callback=fn void?(CaptureView capture,Released released,Context target,ui::windows::Context window);
struct Capture @private {WeakTarget target;PayloadType value;Callback callback;ui::windows::VisualOrigin origin;gpui::Subscription token;}
fn void drop_capture(void* state) @private
{Capture* capture=state;$if $defined(PayloadType.dispose):capture.value.dispose();$endif mem::free(capture);}
fn void? deliver(void* state,gpui::App* app,gpui::ScopeToken dying) @private
{
    Capture* capture=state;Target target=capture.target.upgrade()!;defer target.release()!!;
    ui::windows::ObserverWindowScope window=ui::windows::enter_observer_window(app,target.id(app)!,capture.origin,true)!;
    if(!window.available)return;defer ui::windows::leave_observer_window(&window);
    Context context=entity::begin{TargetType}(target,app,true)!;defer entity::finish{TargetType}(&context)!!;
    capture.callback({capture.token,context.scope},{dying},context,window.context)!;
}
fn gpui::Subscription? adopt_in(gpui::App* app,Source source,Target target,ui::windows::VisualOrigin origin,PayloadType* payload,Callback callback)
{
    gpui::observer_capture_source(app,payload)!;if(!callback)return gpui::INVALID_CALLBACK~;
    (void)gpui::observer_room(app,false)!;gpui::EntityId subject=source.id(app)!;gpui::EntityId owner=target.id(app)!;
    if(origin.app()! != app)return gpui::WRONG_APP~;(void)origin.window_handle()!;
    gpui::ReleaseAdmission admission=gpui::reserve_release_subject(app,subject,SourceType)!;defer gpui::cancel_release_admission(&admission);
    release_observation::Box{SourceType,PayloadType}* box=admission.fresh ? mem::new(release_observation::Box{SourceType,PayloadType}) : null;defer catch mem::free(box);
    Capture* capture=mem::new(Capture);defer catch mem::free(capture);
    capture.target=target.downgrade()!;capture.value=*payload;capture.callback=callback;capture.origin=origin;
    gpui::Subscription result=gpui::subscribe(app,subject,owner,capture,null,&drop_capture,false)!;capture.token=result;
    gpui::ObserverSlot* slot=&app.observers[result.slot-1];slot.kind=gpui::EffectKind.RELEASED;slot.release_deliver=&deliver;slot.payload=&capture.value;slot.value_type=PayloadType;
    gpui::commit_release_admission(&admission,box,box ? &box.value : null,box ? &box.present : null,&release_observation::adopt_dying{SourceType,PayloadType},&release_observation::drop_dying{SourceType,PayloadType});
    *payload={};return result;
}
macro gpui::Subscription? observe_release_in(gpui::App* app,Source source,Target target,ui::windows::VisualOrigin origin,PayloadType payload,Callback callback)
{$assert !$defined(PayloadType.dispose) : "Disposable release capture requires adopt_in or clone_in";return adopt_in(app,source,target,origin,&payload,callback);}
macro gpui::Subscription? clone_in(gpui::App* app,Source source,Target target,ui::windows::VisualOrigin origin,PayloadType payload,Callback callback)
{
    $assert $defined(PayloadType.clone) : "Release capture cloning requires explicit clone";
    PayloadType copy=payload.clone()!;bool admitted=false;
    $if $defined(PayloadType.dispose):defer if(!admitted)copy.dispose();$endif
    gpui::Subscription result=adopt_in(app,source,target,origin,&copy,callback)!;admitted=true;return result;
}
