// subscribe_in selected from pinned GPUI app/context.rs:336-360,911-932.
// Zed Industries, Apache-2.0. Explicit C3 capture ownership and checked scopes.
module gpui::window_subscription <SourceType,EventType,TargetType,PayloadType>;
import gpui @public,gpui::entity @public,gpui::window_observer_values,gpui::event_values,ui::windows @public;
alias entity=module gpui::entity;
alias windows=module ui::windows;
alias Source=entity::Entity{SourceType};alias Target=entity::Entity{TargetType};
alias WeakSource=entity::WeakEntity{SourceType};alias WeakTarget=entity::WeakEntity{TargetType};
alias Context=entity::Context{TargetType};alias View=window_observer_values::View{PayloadType};
alias Event=event_values::View{EventType};
alias Callback=fn void?(View capture,WeakSource source,Event event,Context target,windows::Context window);
struct Capture @private {WeakSource source;WeakTarget target;PayloadType value;Callback callback;gpui::Subscription token;}
fn void drop_capture(void* state) @private
{
    Capture* capture=state;
    $if $defined(PayloadType.dispose):capture.value.dispose();$endif
    mem::free(capture);
}
fn void? deliver(void* state,gpui::App* app,gpui::EventToken event) @private
{
    Capture* capture=state;
    Source source=capture.source.upgrade()!;defer source.release()!!;
    Target target=capture.target.upgrade()!;defer target.release()!!;
    gpui::EntityId id=target.id(app)!;
    windows::ObserverWindowScope window=windows::enter_observer_window(app,id,{},false)!;
    if(!window.available)return;defer windows::leave_observer_window(&window);
    Context context=entity::begin{TargetType}(target,app,true)!;defer entity::finish{TargetType}(&context)!!;
    capture.callback({capture.token,context.scope},capture.source,{event},context,window.context)!;
}
fn gpui::Subscription? adopt_in(gpui::App* app,Source source,Target target,windows::VisualOrigin origin,PayloadType* payload,Callback callback)
{
    gpui::validate_app(app)!;
    if(!payload)return gpui::INVALID_ENTITY_STATE~;
    if(!callback)return gpui::INVALID_CALLBACK~;
    gpui::observer_capture_source(app,payload)!;
    (void)gpui::observer_room(app)!;
    gpui::EntityId subject=source.id(app)!;gpui::EntityId owner=target.id(app)!;
    gpui::WindowSeed seed=windows::prepare_observer_window(app,origin,owner,true)!;defer gpui::cancel_window_seed(app,&seed);
    Capture* capture=mem::new(Capture);defer catch mem::free(capture);
    capture.source=source.downgrade()!;capture.target=target.downgrade()!;capture.callback=callback;capture.value=*payload;
    gpui::Subscription result=gpui::subscribe(app,subject,owner,capture,null,&drop_capture)!;
    capture.token=result;gpui::ObserverSlot* slot=&app.observers[result.slot-1];slot.payload=&capture.value;slot.value_type=PayloadType;
    slot.kind=gpui::EffectKind.EVENT;slot.event_type=EventType;slot.event_deliver=&deliver;slot.after_event=app.event_serial;
    gpui::commit_window_seed(app,&seed,owner);*payload={};return result;
}
macro gpui::Subscription? subscribe_in(gpui::App* app,Source source,Target target,windows::VisualOrigin origin,PayloadType payload,Callback callback)
{
    $assert !$defined(PayloadType.dispose) : "Disposable window observer capture requires adopt_in or clone_in";
    return adopt_in(app,source,target,origin,&payload,callback);
}
macro gpui::Subscription? clone_in(gpui::App* app,Source source,Target target,windows::VisualOrigin origin,PayloadType payload,Callback callback)
{
    $assert $defined(PayloadType.clone) : "Window observer capture cloning requires explicit clone";
    PayloadType owned=payload.clone()!;bool admitted=false;
    $if $defined(PayloadType.dispose):defer if(!admitted)owned.dispose();$endif
    gpui::Subscription result=adopt_in(app,source,target,origin,&owned,callback)!;admitted=true;return result;
}
