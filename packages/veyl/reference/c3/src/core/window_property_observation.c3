// Source immediate visibility/appearance/display/button-layout registrations,
// context.rs426-481, Zed f0d896f2c18a543335eb155f729d36b624695591, Apache-2.0.
// Copied notices run at the next explicit App.flush after mutation scopes exit.
// Weak targets, explicit adopt/clone and expiring typed capture views are C3
// ownership adaptations; assigning a Subscription/capture does not retain it.
module gpui::window_property_observation <TargetType,PayloadType>;
import gpui @public,gpui::entity @public,gpui::lifecycle_values,ui::windows @public;
alias Target=entity::Entity{TargetType};alias WeakTarget=entity::WeakEntity{TargetType};alias Context=entity::Context{TargetType};alias CaptureView=lifecycle_values::View{PayloadType};
alias Callback=fn void?(CaptureView capture,ui::windows::WindowPropertyChange change,Context target,ui::windows::Context window);
struct Capture @private {WeakTarget target;PayloadType value;Callback callback;ui::windows::VisualOrigin origin;gpui::Subscription token;}
fn void drop_capture(void* state) @private
{Capture* capture=state;$if $defined(PayloadType.dispose):capture.value.dispose();$endif mem::free(capture);}
fn void? deliver(void* state,gpui::App* app,gpui::WindowNotice notice) @private
{
    Capture* capture=state;Target target=capture.target.upgrade()!;defer target.release()!!;
    ui::windows::ObserverWindowScope window=ui::windows::enter_observer_window(app,target.id(app)!,capture.origin,true)!;
    if(!window.available)return;defer ui::windows::leave_observer_window(&window);
    Context context=entity::begin{TargetType}(target,app,true)!;defer entity::finish{TargetType}(&context)!!;
    ui::windows::WindowPropertyChange change={(ui::windows::WindowPropertyKind)((uint)notice.kind-2),notice.property.value,notice.serial};
    capture.callback({capture.token,context.scope},change,context,window.context)!;
}
fn gpui::Subscription? adopt_kind(gpui::App* app,Target target,ui::windows::VisualOrigin origin,PayloadType* payload,Callback callback,gpui::WindowNoticeKind kind) @private
{
    gpui::observer_capture_source(app,payload)!;if(!callback)return gpui::INVALID_CALLBACK~;
    (void)gpui::observer_room(app,false)!;gpui::EntityId owner=target.id(app)!;
    if(origin.app()! != app)return gpui::WRONG_APP~;ui::windows::AnyWindowHandle window=origin.window_handle()!;
    ui::windows::initialize_property_observer(window,(ui::windows::WindowPropertyKind)((uint)kind-2))!;(void)gpui::lifecycle_state(app);
    Capture* capture=mem::new(Capture);defer catch mem::free(capture);
    capture.target=target.downgrade()!;capture.value=*payload;capture.callback=callback;capture.origin=origin;
    gpui::Subscription result=gpui::subscribe(app,{},owner,capture,null,&drop_capture,false)!;capture.token=result;
    gpui::ObserverSlot* slot=&app.observers[result.slot-1];slot.kind=gpui::EffectKind.WINDOW_LIFECYCLE;slot.window_deliver=&deliver;slot.payload=&capture.value;slot.value_type=PayloadType;
    slot.lifecycle_kind=kind;slot.lifecycle_route=ui::windows::window_route(window);*payload={};return result;
}

fn gpui::Subscription? adopt_visibility(gpui::App* app,Target target,ui::windows::VisualOrigin origin,PayloadType* payload,Callback callback)=>adopt_kind(app,target,origin,payload,callback,gpui::WindowNoticeKind.VISIBILITY);
macro gpui::Subscription? observe_visibility(gpui::App* app,Target target,ui::windows::VisualOrigin origin,PayloadType payload,Callback callback) { $assert !$defined(PayloadType.dispose) : "Disposable property capture requires adopt or clone"; return adopt_visibility(app,target,origin,&payload,callback); }
macro gpui::Subscription? clone_visibility(gpui::App* app,Target target,ui::windows::VisualOrigin origin,PayloadType payload,Callback callback) { $assert $defined(PayloadType.clone) : "Property capture clone requires explicit clone"; PayloadType copy=payload.clone()!;bool admitted=false;$if $defined(PayloadType.dispose):defer if(!admitted)copy.dispose();$endif gpui::Subscription result=adopt_visibility(app,target,origin,&copy,callback)!;admitted=true;return result; }
fn gpui::Subscription? adopt_appearance(gpui::App* app,Target target,ui::windows::VisualOrigin origin,PayloadType* payload,Callback callback)=>adopt_kind(app,target,origin,payload,callback,gpui::WindowNoticeKind.APPEARANCE);
macro gpui::Subscription? observe_appearance(gpui::App* app,Target target,ui::windows::VisualOrigin origin,PayloadType payload,Callback callback) { $assert !$defined(PayloadType.dispose) : "Disposable property capture requires adopt or clone"; return adopt_appearance(app,target,origin,&payload,callback); }
macro gpui::Subscription? clone_appearance(gpui::App* app,Target target,ui::windows::VisualOrigin origin,PayloadType payload,Callback callback) { $assert $defined(PayloadType.clone) : "Property capture clone requires explicit clone"; PayloadType copy=payload.clone()!;bool admitted=false;$if $defined(PayloadType.dispose):defer if(!admitted)copy.dispose();$endif gpui::Subscription result=adopt_appearance(app,target,origin,&copy,callback)!;admitted=true;return result; }
fn gpui::Subscription? adopt_display(gpui::App* app,Target target,ui::windows::VisualOrigin origin,PayloadType* payload,Callback callback)=>adopt_kind(app,target,origin,payload,callback,gpui::WindowNoticeKind.DISPLAY);
macro gpui::Subscription? observe_display(gpui::App* app,Target target,ui::windows::VisualOrigin origin,PayloadType payload,Callback callback) { $assert !$defined(PayloadType.dispose) : "Disposable property capture requires adopt or clone"; return adopt_display(app,target,origin,&payload,callback); }
macro gpui::Subscription? clone_display(gpui::App* app,Target target,ui::windows::VisualOrigin origin,PayloadType payload,Callback callback) { $assert $defined(PayloadType.clone) : "Property capture clone requires explicit clone"; PayloadType copy=payload.clone()!;bool admitted=false;$if $defined(PayloadType.dispose):defer if(!admitted)copy.dispose();$endif gpui::Subscription result=adopt_display(app,target,origin,&copy,callback)!;admitted=true;return result; }
fn gpui::Subscription? adopt_button_layout(gpui::App* app,Target target,ui::windows::VisualOrigin origin,PayloadType* payload,Callback callback)=>adopt_kind(app,target,origin,payload,callback,gpui::WindowNoticeKind.BUTTON_LAYOUT);
macro gpui::Subscription? observe_button_layout(gpui::App* app,Target target,ui::windows::VisualOrigin origin,PayloadType payload,Callback callback) { $assert !$defined(PayloadType.dispose) : "Disposable property capture requires adopt or clone"; return adopt_button_layout(app,target,origin,&payload,callback); }
macro gpui::Subscription? clone_button_layout(gpui::App* app,Target target,ui::windows::VisualOrigin origin,PayloadType payload,Callback callback) { $assert $defined(PayloadType.clone) : "Property capture clone requires explicit clone"; PayloadType copy=payload.clone()!;bool admitted=false;$if $defined(PayloadType.dispose):defer if(!admitted)copy.dispose();$endif gpui::Subscription result=adopt_button_layout(app,target,origin,&copy,callback)!;admitted=true;return result; }
