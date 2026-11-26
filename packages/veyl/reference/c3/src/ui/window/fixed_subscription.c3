// Window::subscribe selected from GPUI window.rs:2860, Zed Industries,
// Apache-2.0, f0d896f2c18a543335eb155f729d36b624695591. Fixed Window route;
// typed event/capture views expire at their existing checked callback scopes.
module ui::window_subscription <SourceType,EventType,PayloadType>;
import gpui @public,gpui::entity @public,gpui::window_observer_values,gpui::event_values,ui::windows @public;
alias Source=entity::Entity{SourceType};alias WeakSource=entity::WeakEntity{SourceType};
alias View=window_observer_values::View{PayloadType};alias Event=event_values::View{EventType};
alias Callback=fn void?(View capture,WeakSource source,Event event,ui::windows::Context window);
struct Capture @private {WeakSource source;PayloadType value;Callback callback;ui::windows::VisualOrigin origin;gpui::Subscription token;}
fn void drop_capture(void* state) @private
{Capture* capture=state;$if $defined(PayloadType.dispose):capture.value.dispose();$endif mem::free(capture);}
fn void? deliver(void* state,gpui::App* app,gpui::EventToken event) @private
{
    Capture* capture=state;Source source=capture.source.upgrade()!;defer source.release()!!;
    gpui::EntityId subject=source.id(app)!;
    ui::windows::ObserverWindowScope window=ui::windows::enter_observer_window(app,subject,capture.origin,true)!;
    if(!window.available){capture.token.cancel()!;return;}
    defer ui::windows::leave_observer_window(&window);
    gpui::ScopeToken scope=gpui::begin_scope(app,subject,true)!;defer gpui::end_scope(scope);
    capture.callback({capture.token,scope},capture.source,{event},window.context)!;
}
fn gpui::Subscription? adopt(gpui::App* app,Source source,ui::windows::VisualOrigin origin,PayloadType* payload,Callback callback)
{
    gpui::observer_capture_source(app,payload)!;if(!callback)return gpui::INVALID_CALLBACK~;
    (void)gpui::observer_room(app)!;gpui::EntityId subject=source.id(app)!;
    if(origin.app()! != app)return gpui::WRONG_APP~;ui::windows::AnyWindowHandle window=origin.window_handle()!;
    Capture* capture=mem::new(Capture);defer catch mem::free(capture);
    capture.source=source.downgrade()!;capture.value=*payload;capture.callback=callback;capture.origin=origin;
    gpui::Subscription result=gpui::subscribe(app,subject,subject,capture,null,&drop_capture)!;capture.token=result;
    gpui::ObserverSlot* slot=&app.observers[result.slot-1];slot.payload=&capture.value;slot.value_type=PayloadType;
    slot.kind=gpui::EffectKind.EVENT;slot.event_type=EventType;slot.event_deliver=&deliver;slot.after_event=app.event_serial;
    slot.lifecycle_route=ui::windows::window_route(window);*payload={};return result;
}
macro gpui::Subscription? subscribe(gpui::App* app,Source source,ui::windows::VisualOrigin origin,PayloadType payload,Callback callback)
{$assert !$defined(PayloadType.dispose):"Disposable fixed window capture requires adopt or clone_owned";return adopt(app,source,origin,&payload,callback);}
macro gpui::Subscription? clone_owned(gpui::App* app,Source source,ui::windows::VisualOrigin origin,PayloadType payload,Callback callback)
{
    $assert $defined(PayloadType.clone):"Fixed window capture cloning requires explicit clone";
    PayloadType copy=payload.clone()!;bool admitted=false;$if $defined(PayloadType.dispose):defer if(!admitted)copy.dispose();$endif
    gpui::Subscription result=adopt(app,source,origin,&copy,callback)!;admitted=true;return result;
}
