// Pinned GPUI Context<T>::on_next_frame (app/context.rs 283�294) and
// Window::request_animation_frame use a checked target on the next accepted
// Window frame. C3 uses explicit weak upgrade and release, not closure retains.
module ui::window_frame_context <TargetType,PayloadType>;
import gpui @public,gpui::entity @public,ui::windows @public,ui::window_frame @public,ownership;
alias windows=module ui::windows;
alias entity=module gpui::entity;
alias View=window_frame::View{PayloadType};
alias Callback=fn void?(View capture,entity::Context{TargetType} model,windows::Context window,gpui::FrameTick tick);
struct Capture @private {PayloadType value;entity::WeakEntity{TargetType} target;Callback callback;}
fn void dispose(void* pointer) @private
{Capture* capture=pointer;$if $defined(PayloadType.dispose):capture.value.dispose();$endif mem::free(capture);}
fn void? deliver(void* pointer,windows::Context window,windows::NextFrameScope scope,gpui::FrameTick tick) @private
{
    Capture* capture=pointer;
    entity::Entity{TargetType}? upgraded=capture.target.upgrade();
    if(catch error=upgraded){
        if(error==ownership::STALE_HANDLE||error==gpui::ENTITY_CANCELLED||error==gpui::APP_CLOSED){windows::NextFrameHandle handle=scope.handle;handle.cancel()!;return;}
        return error~;
    }
    entity::Entity{TargetType} target=upgraded;defer target.release()!!;
    target.@update(window.app()!;entity::Context{TargetType} model){capture.callback({scope},model,window,tick)!;}!;
}
fn windows::NextFrameHandle? adopt(entity::Context{TargetType} context,windows::Context window,PayloadType* source,Callback callback,uint delay_ms=gpui::DEFAULT_FRAME_INTERVAL_MS)
{
    if(!callback)return gpui::INVALID_CALLBACK~;
    gpui::App* app=context.app()!;
    if(window.app()! != app)return gpui::WRONG_APP~;
    if(!source)return gpui::INVALID_ENTITY_STATE~;
    windows::NextFrameScheduler scheduler=window.frame_scheduler()!;
    windows::NextFrameAdmission admission=windows::admit_next_frame(scheduler,source,delay_ms)!;defer admission.dispose();
    entity::WeakEntity{TargetType} weak=context.weak_entity()!;
    Capture* capture=mem::new(Capture);capture.value=*source;capture.target=weak;capture.callback=callback;
    windows::NextFrameHandle handle=windows::publish_next_frame(&admission,PayloadType,capture,&capture.value,&deliver,&dispose);
    *source={};return handle;
}
macro windows::NextFrameHandle? schedule(entity::Context{TargetType} context,windows::Context window,PayloadType value,Callback callback,uint delay_ms=gpui::DEFAULT_FRAME_INTERVAL_MS)
{
    $assert !$defined(PayloadType.dispose):"Disposable next-frame captures require explicit adopt";
    return adopt(context,window,&value,callback,delay_ms);
}

module gpui::entity <Type>;
import gpui @public,ui::windows @public,ui::window_frame @public,ownership;
alias window_frames=module ui::window_frame;
alias frame_windows=module ui::windows;
alias NextFrameCallback=fn void?(Context model,frame_windows::Context window,gpui::FrameTick tick);
struct NextFrameTarget @private {WeakEntity target;NextFrameCallback callback;bool notify;}
fn void? deliver_context_next_frame(window_frames::View{NextFrameTarget} view,frame_windows::Context window,gpui::FrameTick tick) @private
{
    NextFrameTarget state=view.read()!;
    Entity? upgraded=state.target.upgrade();
    if(catch error=upgraded){
        if(error==ownership::STALE_HANDLE||error==gpui::ENTITY_CANCELLED||error==gpui::APP_CLOSED){frame_windows::NextFrameHandle handle=view.handle()!;handle.cancel()!;return;}
        return error~;
    }
    Entity target=upgraded;defer target.release()!!;
    target.@update(window.app()!;Context context){if(state.notify){context.notify()!;}else{state.callback(context,window,tick)!;}}!;
}
fn frame_windows::NextFrameHandle? Context.on_next_frame(self,frame_windows::Context window,NextFrameCallback callback,uint delay_ms=gpui::DEFAULT_FRAME_INTERVAL_MS)
{
    if(!callback)return gpui::INVALID_CALLBACK~;
    gpui::App* app=self.app()!;if(window.app()! != app)return gpui::WRONG_APP~;
    return window_frames::schedule{NextFrameTarget}(window.frame_scheduler()!,{self.weak_entity()!,callback,false},&deliver_context_next_frame,delay_ms);
}
fn frame_windows::NextFrameHandle? Context.request_animation_frame(self,frame_windows::Context window,uint delay_ms=gpui::DEFAULT_FRAME_INTERVAL_MS)
{
    gpui::App* app=self.app()!;if(window.app()! != app)return gpui::WRONG_APP~;
    return window_frames::schedule{NextFrameTarget}(window.frame_scheduler()!,{self.weak_entity()!,null,true},&deliver_context_next_frame,delay_ms);
}

module ui::windows;
import gpui @public,ui::window_frame;
alias WindowNextFrameCallback=fn void?(Context window,gpui::FrameTick tick);
struct NextFrameCallbackCapture @private {WindowNextFrameCallback callback;}
fn void? deliver_window_next_frame(window_frame::View{NextFrameCallbackCapture} view,Context window,gpui::FrameTick tick) @private
{view.read()!.callback(window,tick)!;}
fn NextFrameHandle? AnyWindowHandle.on_next_frame(self,WindowNextFrameCallback callback,uint delay_ms=gpui::DEFAULT_FRAME_INTERVAL_MS)
{
    if(!callback)return gpui::INVALID_CALLBACK~;
    return window_frame::schedule{NextFrameCallbackCapture}(self.frame_scheduler()!,{callback},&deliver_window_next_frame,delay_ms);
}
fn NextFrameHandle? Context.on_next_frame(self,WindowNextFrameCallback callback,uint delay_ms=gpui::DEFAULT_FRAME_INTERVAL_MS)
{(void)context_data(self)!;return self.handle.on_next_frame(callback,delay_ms);}
struct NextFrameRefresh @private {uint unused;}
fn void? refresh_next_frame(window_frame::View{NextFrameRefresh} view,Context window,gpui::FrameTick tick) @private
{window.refresh()!;}
fn NextFrameHandle? Context.request_animation_frame(self,uint delay_ms=gpui::DEFAULT_FRAME_INTERVAL_MS)
{return window_frame::schedule{NextFrameRefresh}(self.frame_scheduler()!,{},&refresh_next_frame,delay_ms);}
