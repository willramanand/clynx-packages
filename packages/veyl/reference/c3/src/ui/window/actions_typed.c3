module ui::window::action_capture <PayloadType>;
import ui::windows @public;
struct View {windows::ActionControl control;}
fn PayloadType*? access(View view) @private
{
    windows::ActionDispatchState* state=windows::action_control(view.control)!;
    if(state.consumer.payload_type!=PayloadType)return windows::TYPE_MISMATCH~;
    return state.consumer.payload;
}
macro PayloadType? View.read(self)
{$assert !$defined(PayloadType.dispose):"Owned action captures require clone_owned";return *access(self)!;}
macro void? View.set(self,PayloadType value)
{$assert !$defined(PayloadType.dispose):"Owned action captures require explicit operations";*access(self)! = value;}
macro PayloadType? View.clone_owned(self)
{$assert $defined(PayloadType.clone):"Owned action captures require explicit clone";return access(self)!.clone();}

module ui::window::actions <TargetType,PayloadType>;
import gpui @public,gpui::entity @public,ui::windows @public,ui::elements,ui::window::action_capture;
alias Target=entity::Entity{TargetType};alias Model=entity::Context{TargetType};
alias CaptureView=action_capture::View{PayloadType};
alias Callback=fn void?(CaptureView capture,elements::ActionEntry entry,windows::ActionControl control,Model model,windows::Context window);
struct Capture @private {windows::ActionConsumer header;entity::WeakEntity{TargetType} target;PayloadType value;Callback callback;gpui::App* app;}
fn void drop_capture(void* state) @private
{Capture* capture=state;gpui::App* app=capture.app;bool previous=app.global_mutating;app.global_mutating=true;defer app.global_mutating=previous;$if $defined(PayloadType.dispose):capture.value.dispose();$endif mem::free(capture);}
fn void? deliver(void* state,windows::Context window,elements::ActionEntry entry,windows::ActionControl control) @private
{
    Capture* capture=state;Target target=capture.target.upgrade()!;defer target.release()!!;
    Model model=entity::begin{TargetType}(target,window.handle.registry.app,true)!;defer entity::finish{TargetType}(&model)!!;
    windows::ActionDispatchState* dispatch=windows::context_data(window)!.action_dispatch;dispatch.model=model.scope;defer dispatch.model={};control.model=model.scope;
    capture.callback({control},entry,control,model,window)!;
}
fn windows::ActionBinding? adopt(windows::AnyWindowHandle window,Target target,PayloadType* payload,Callback callback)
{
    windows::Record* record=windows::access(window)!;
    if(!payload || !callback)return gpui::INVALID_CALLBACK~;
    (void)target.id(window.registry.app)!;
    gpui::observer_capture_source(window.registry.app,payload)!;
    if(record.action_consumer)return windows::ACTION_CONSUMER_BUSY~;
    if(record.action_generation==ulong::max)return gpui::GENERATION_EXHAUSTED~;
    entity::WeakEntity{TargetType} weak=target.downgrade()!;
    Capture* capture=mem::new(Capture);capture.target=weak;capture.value=*payload;capture.callback=callback;capture.app=window.registry.app;
    capture.header={&deliver,&drop_capture,&capture.value,PayloadType,++record.action_generation,false,false,false};
    record.action_consumer=&capture.header;*payload={};return {window,record.action_generation,false};
}
macro windows::ActionBinding? on_action(windows::AnyWindowHandle window,Target target,PayloadType payload,Callback callback)
{$assert !$defined(PayloadType.dispose):"Disposable action capture requires adopt or clone";return adopt(window,target,&payload,callback);}
macro windows::ActionBinding? clone(windows::AnyWindowHandle window,Target target,PayloadType payload,Callback callback)
{
    $assert $defined(PayloadType.clone):"Action capture clone requires explicit clone";
    PayloadType copy=payload.clone()!;bool admitted=false;$if $defined(PayloadType.dispose):defer if(!admitted)copy.dispose();$endif
    windows::ActionBinding result=adopt(window,target,&copy,callback)!;admitted=true;return result;
}
