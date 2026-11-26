module ui::window::close_capture <PayloadType>;
import ui::windows @public;
struct View {windows::CloseControl control;}
fn PayloadType*? access(View view) @private
{
    windows::CloseCallback* callback=windows::close_capture(view.control)!;
    if(callback.payload_type!=PayloadType)return windows::TYPE_MISMATCH~;
    return callback.payload;
}
macro PayloadType? View.read(self)
{$assert !$defined(PayloadType.dispose):"Disposable close captures require clone_owned";return *access(self)!;}
macro void? View.set(self,PayloadType value)
{$assert !$defined(PayloadType.dispose):"Disposable close captures require explicit operations";*access(self)! = value;}
macro PayloadType? View.clone_owned(self)
{$assert $defined(PayloadType.clone):"Close capture clone requires explicit clone";return access(self)!.clone();}

module ui::window::should_close <TargetType,PayloadType>;
import gpui @public,gpui::entity @public,ui::windows @public,ui::window::close_capture;
alias Target=entity::Entity{TargetType};alias Model=entity::Context{TargetType};alias CaptureView=close_capture::View{PayloadType};
alias Callback=fn bool?(CaptureView capture,Model model,windows::Context window);
struct Capture @private {windows::CloseCallback header;entity::WeakEntity{TargetType} target;PayloadType value;Callback callback;gpui::App* app;}
fn void drop_capture(void* state) @private
{Capture* capture=state;gpui::App* app=capture.app;bool previous=app.global_mutating;app.global_mutating=true;defer app.global_mutating=previous;$if $defined(PayloadType.dispose):capture.value.dispose();$endif mem::free(capture);}
fn bool? deliver(void* state,windows::Context window,windows::CloseControl control) @private
{
    Capture* capture=state;
    // Pinned asynchronous Window update defaults to accepting close when its
    // callback route is unavailable. An expired weak model is adapted likewise.
    Target? upgraded=capture.target.upgrade();if(catch upgraded)return true;
    Target target=upgraded;defer target.release()!!;
    Model model=entity::begin{TargetType}(target,window.handle.registry.app,true)!;defer entity::finish{TargetType}(&model)!!;
    return capture.callback({control},model,window);
}
// Native Host windows must be created with Options.close_requests=true.
// Registration replaces the previous handler. A copied binding aliases its
// checked cancellation authority; payload assignment performs no retain.
fn windows::CloseBinding? adopt(windows::AnyWindowHandle window,Target target,PayloadType* payload,Callback callback)
{
    windows::Record* record=windows::access(window)!;
    if(!payload||!callback)return gpui::INVALID_CALLBACK~;
    if(window.registry.mutating||window.registry.app.global_mutating)return gpui::GLOBAL_BUSY~;
    (void)target.id(window.registry.app)!;gpui::observer_capture_source(window.registry.app,payload)!;
    windows::CloseState* state=record.close_state;
    if(state&&state.callback&&state.callback.running)return windows::CLOSE_CALLBACK_BUSY~;
    if(state&&state.generation==ulong::max)return gpui::GENERATION_EXHAUSTED~;
    entity::WeakEntity{TargetType} weak=target.downgrade()!;
    Capture* capture=mem::new(Capture);defer catch mem::free(capture);
    if(!state){state=mem::new(windows::CloseState);record.close_state=state;}
    capture.target=weak;capture.value=*payload;capture.callback=callback;capture.app=window.registry.app;
    capture.header={&deliver,&drop_capture,&capture.value,PayloadType,++state.generation,false,false};
    windows::retire_close_callback(record);state.callback=&capture.header;*payload={};
    return {window,state.generation};
}
macro windows::CloseBinding? on_should_close(windows::AnyWindowHandle window,Target target,PayloadType payload,Callback callback)
{$assert !$defined(PayloadType.dispose):"Disposable close capture requires adopt or clone";return adopt(window,target,&payload,callback);}
macro windows::CloseBinding? clone(windows::AnyWindowHandle window,Target target,PayloadType payload,Callback callback)
{
    $assert $defined(PayloadType.clone):"Close capture clone requires explicit clone";
    PayloadType copy=payload.clone()!;bool admitted=false;$if $defined(PayloadType.dispose):defer if(!admitted)copy.dispose();$endif
    windows::CloseBinding result=adopt(window,target,&copy,callback)!;admitted=true;return result;
}
