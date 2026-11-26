module ui::window::typed_actions <TargetType,PayloadType>;
import gpui::action_transport,gpui @public,gpui::entity @public,ui::windows @public,ui::elements,ui::window::action_capture;
alias Target=entity::Entity{TargetType};alias Model=entity::Context{TargetType};
alias CaptureView=action_capture::View{PayloadType};
alias Callback=fn void?(CaptureView capture,gpui::ActionView action,elements::ActionEntry entry,windows::ActionControl control,Model model,windows::Context window);
struct Capture @private {windows::ActionConsumer header;entity::WeakEntity{TargetType} target;PayloadType value;Callback callback;gpui::App* app;}
fn void drop_capture(void* state) @private
{Capture* capture=state;gpui::App* app=capture.app;bool previous=app.global_mutating;app.global_mutating=true;defer app.global_mutating=previous;$if $defined(PayloadType.dispose):capture.value.dispose();$endif mem::free(capture);}
fn void? deliver(void* state,windows::Context window,elements::ActionEntry entry,windows::ActionControl control) @private
{
    Capture* capture=state;Target target=capture.target.upgrade()!;defer target.release()!!;
    Model model=entity::begin{TargetType}(target,window.handle.registry.app,true)!;defer entity::finish{TargetType}(&model)!!;
    windows::ActionDispatchState* dispatch=windows::context_data(window)!.action_dispatch;
    dispatch.model=model.scope;defer dispatch.model={};control.model=model.scope;
    action_transport::@with_view(dispatch.action;gpui::ActionView view)
    {capture.callback({control},view,entry,control,model,window)!;}!;
}
fn windows::ActionBinding? adopt(windows::AnyWindowHandle window,Target target,PayloadType* payload,Callback callback)
{
    windows::Record* record=windows::access(window)!;
    if(!payload || !callback)return gpui::INVALID_CALLBACK~;
    (void)target.id(window.registry.app)!;gpui::observer_capture_source(window.registry.app,payload)!;
    if(record.typed_action_consumer)return windows::ACTION_CONSUMER_BUSY~;
    if(record.action_generation==ulong::max)return gpui::GENERATION_EXHAUSTED~;
    entity::WeakEntity{TargetType} weak=target.downgrade()!;
    Capture* capture=mem::new(Capture);capture.target=weak;capture.value=*payload;capture.callback=callback;capture.app=window.registry.app;
    capture.header={.deliver=&deliver,.drop=&drop_capture,.payload=&capture.value,.payload_type=PayloadType,.generation=++record.action_generation,.typed=true};
    record.typed_action_consumer=&capture.header;*payload={};return {window,record.action_generation,true};
}
macro windows::ActionBinding? on_typed_action(windows::AnyWindowHandle window,Target target,PayloadType payload,Callback callback)
{$assert !$defined(PayloadType.dispose):"Disposable action capture requires adopt";return adopt(window,target,&payload,callback);}
