// Typed adopted frame captures. C3 assignment does not retain resources;
// only successful publication clears the caller's adopted source.
module ui::window_frame <PayloadType>;
import gpui @public,ui::windows @public;
alias windows=module ui::windows;
struct View { windows::NextFrameScope scope; }
alias Callback=fn void?(View capture,windows::Context window,gpui::FrameTick tick);
struct Capture @private { PayloadType value; Callback callback; }
fn void dispose(void* pointer) @private
{
    Capture* capture=pointer;
    $if $defined(PayloadType.dispose): capture.value.dispose(); $endif
    mem::free(capture);
}
fn void? deliver(void* pointer,windows::Context window,windows::NextFrameScope scope,gpui::FrameTick tick) @private
{ Capture* capture=pointer; capture.callback({scope},window,tick)!; }
fn windows::NextFrameHandle? adopt(windows::NextFrameScheduler scheduler,PayloadType* source,Callback callback,uint delay_ms=gpui::DEFAULT_FRAME_INTERVAL_MS)
{
    if (!callback) return gpui::INVALID_CALLBACK~;
    if (!source) return gpui::INVALID_ENTITY_STATE~;
    windows::NextFrameAdmission admission=windows::admit_next_frame(scheduler,source,delay_ms)!; defer admission.dispose();
    Capture* capture=mem::new(Capture); capture.value=*source; capture.callback=callback;
    windows::NextFrameHandle handle=windows::publish_next_frame(&admission,PayloadType,capture,&capture.value,&deliver,&dispose);
    *source={}; return handle;
}
macro windows::NextFrameHandle? schedule(windows::NextFrameScheduler scheduler,PayloadType value,Callback callback,uint delay_ms=gpui::DEFAULT_FRAME_INTERVAL_MS)
{
    $assert !$defined(PayloadType.dispose) : "Disposable frame captures require explicit adopt";
    return adopt(scheduler,&value,callback,delay_ms);
}
fn PayloadType*? access(View view) @private => windows::next_frame_payload(view.scope,PayloadType)!;
macro PayloadType? View.read(self)
{ $assert !$defined(PayloadType.dispose) : "Disposable frame captures require explicit clone_owned or typed access"; return *access(self)!; }
macro void? View.set(self,PayloadType value)
{ $assert !$defined(PayloadType.dispose) : "Disposable frame captures require explicit adopt_state"; PayloadType* state=access(self)!; if (self.scope.handle.origin.owner.global_mutating) return gpui::GLOBAL_BUSY~; *state=value; }
macro PayloadType? View.clone_owned(self)
{ $assert $defined(PayloadType.clone) : "Frame capture cloning requires explicit clone"; return access(self)!.clone(); }
fn PayloadType? View.take_state(self)
{ PayloadType* state=access(self)!; if (self.scope.handle.origin.owner.global_mutating) return gpui::GLOBAL_BUSY~; PayloadType result=*state; *state={}; return result; }
fn void? View.adopt_state(self,PayloadType* source)
{
    PayloadType* state=access(self)!;
    if (!source || source==state) return gpui::INVALID_ENTITY_STATE~;
    gpui::App* app=self.scope.handle.origin.owner; if (app.global_mutating) return gpui::GLOBAL_BUSY~;
    PayloadType previous=*state; *state=*source; *source={};
    $if $defined(PayloadType.dispose): app.global_mutating=true; defer app.global_mutating=false; previous.dispose(); $endif
}
fn windows::NextFrameHandle? View.handle(self)
{ (void)access(self)!; return self.scope.handle; }
