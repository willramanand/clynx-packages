// Next-frame ownership/order adapted from pinned GPUI window.rs 1928-2085,
// 2922-2944, Zed Industries f0d896f2c18a543335eb155f729d36b624695591,
// Apache-2.0. Windows owns each queue; this C3 prototype uses foreground
// timer deadlines for pacing, not a native display link. Accepted callbacks
// run BEFORE composition, independently of GPU presentation success.
module ui::windows;
import gpui @public;
const NEXT_FRAME_LIMIT=64;
// Non-retaining checked identities. Assignment aliases cancellation authority;
// App storage outlives copied values. Use take/cancel/detach explicitly.
struct NextFrameHandle { VisualOrigin origin; ulong generation; uint slot; }
struct NextFrameScheduler { VisualOrigin origin; }
struct NextFrameScope @private { NextFrameHandle handle; ulong serial; }
alias NextFrameDeliver @private=fn void?(void* capture,Context window,NextFrameScope scope,gpui::FrameTick tick);
struct NextFrameSlot @private
{
    void* capture; void* payload; typeid value_type;
    NextFrameDeliver deliver; gpui::DropFn drop;
    gpui::Deferred timer;
    ulong generation,order,serial;
    gpui::FramePhase phase; fault error; bool occupied,running;
}
struct NextFrameState @private
{
    NextFrameSlot[NEXT_FRAME_LIMIT] slots;
    ulong order,number,last_ms,epoch_ms;
    bool delivering,has_accepted;
}
struct NextFrameAdmission @private
{
    AnyWindowHandle window; NextFrameState* state; gpui::TimerAdmission timer;
    uint slot; bool fresh,published;
}
fn void NextFrameAdmission.dispose(&self)
{if(self.fresh&&!self.published)mem::free(self.state);}
fn NextFrameScheduler? AnyWindowHandle.frame_scheduler(self)
{
    (void)access(self)!;
    if(self.registry.mutating||self.registry.app.global_mutating)return gpui::GLOBAL_BUSY~;
    return {visual_origin(self.registry.app,self)!};
}
fn NextFrameScheduler? Context.frame_scheduler(self)
{(void)context_data(self)!;return self.handle.frame_scheduler();}
fn NextFrameScheduler? next_frame_scheduler(Context window)
{return window.frame_scheduler();}
