// Animation descriptor/sequence policies adapt pinned GPUI elements/animation.rs,
// Zed Industries, Apache-2.0. Millisecond clocks and finite zero-duration policy
// are explicit prototype adaptations, independent of any native presentation API.
module ui::animation;
import std::math;
const STAGE_LIMIT=16;
struct Animation { ulong duration_ms; Easing easing; float max_fps; bool repeating,synced; }
struct Sample { uint stage; float phase,value; bool done,needs_frame; uint wait_ms; }
struct Timeline
{
    Animation[STAGE_LIMIT] stages; uint count,index;
    ulong start_ms,epoch_ms,last_ms;
    Sample last; bool initialized,cancelled;
}
fn Animation animation(ulong duration_ms) => {.duration_ms=duration_ms};
fn Animation Animation.repeat(self) { self.repeating=true; return self; }
fn Animation Animation.repeat_synced(self) { self.repeating=true; self.synced=true; return self; }
fn Animation? Animation.with_easing(self,Easing easing) { self.easing=easing.canonical()!; return self; }
fn Animation Animation.with_max_fps(self,float maximum) { self.max_fps=maximum; return self; }
fn Animation? Animation.canonical(self)
{
    self.easing=self.easing.canonical()!;
    if (!math::is_finite(self.max_fps) || self.max_fps<=0) self.max_fps=0;
    if (self.synced && !self.repeating) return INVALID_ANIMATION~;
    return self;
}
fn uint Animation.wait_ms(self,uint fallback=16)
{
    if (!self.max_fps) return fallback;
    double interval=math::ceil(1000.0/(double)self.max_fps);
    if (interval<1) return 1;
    return interval>=(double)uint::max ? uint::max-1 : (uint)interval;
}
