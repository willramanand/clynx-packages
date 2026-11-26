// GPUI window.rs on_next_frame/request_animation_frame (Zed Industries,
// f0d896f2c18a543335eb155f729d36b624695591, Apache-2.0) inform demand/order.
// This C3 facade is App-global, timer-paced and explicitly after presentation;
// it is not a native/per-window display link. App storage outlives its handles.
module gpui;
import platform::preferences;
excuse { STALE_FRAME, STALE_FRAME_SCOPE, FRAME_BUSY, INVALID_FRAME_CLOCK }
const FRAME_LIMIT=64;
const DEFAULT_FRAME_INTERVAL_MS=16;
enum FramePhase : uint { WAITING, READY, RUNNING, COMPLETE, CANCELLED, FAILED }
struct FrameStatus { FramePhase phase; fault error; }
struct FrameTick { ulong now_ms,delta_ms,number; bool reduce_motion; }
struct FrameHandle { App* app; ulong identity,generation; uint slot; }
struct FrameScheduler { App* app; ulong identity; }
struct FrameScope @private { FrameHandle handle; ulong serial; }
alias FrameDeliver @private = fn void?(void* capture,App* app,FrameScope scope,FrameTick tick);
struct FrameSlot @private
{
    void* capture; void* payload; typeid value_type;
    FrameDeliver deliver; DropFn drop;
    Deferred timer;
    ulong generation,order,serial;
    FramePhase phase; fault error;
    bool occupied,running;
}
struct FrameState @private
{
    FrameSlot[FRAME_LIMIT] slots;
    ulong epoch_ms,order,number,last_ms;
    bool delivering,reduce_motion,has_presented,manual_reduce_motion;
    preferences::FollowPolicy motion_policy;
}
struct FrameAdmission @private
{
    App* app; FrameState* state; TimerAdmission timer;
    uint slot; bool fresh,published;
}
fn void FrameAdmission.dispose(&self)
{ if (self.fresh && !self.published) mem::free(self.state); }
