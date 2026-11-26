// Stateful playback follows pinned GPUI SpringAnimationElement: integrate the
// previously committed target/config before publishing a replacement target.
// The caller owns frame requests; this value never retains or schedules an App.
module ui::animation;
import std::math;
fn void? SpringMotion.init(&self,SpringAnimation animation,ulong now_ms)
{
    animation=animation.canonical()!;
    float initial=animation.has_initial ? animation.initial : animation.target;
    *self={.animation=animation,.state={initial,0},.initial=initial,.last_ms=now_ms,.initialized=true};
}
fn SpringSample? SpringMotion.sample(&self,SpringAnimation animation,ulong now_ms,bool reduce_motion=false)
{
    if (!self.initialized || now_ms<self.last_ms) return INVALID_ANIMATION_CLOCK~;
    if (!spring_state_valid(self.state) || !math::is_finite(self.initial)) return INVALID_SPRING~;
    (void)self.animation.canonical()!;
    animation=animation.canonical()!;
    SpringMotion staged=*self;
    if (animation.playback==SpringPlayback.RUNNING)
    { staged.state=staged.animation.config.step(staged.state,staged.animation.target,(float)((double)(now_ms-self.last_ms)/1000.0))!; }
    staged.animation=animation; staged.last_ms=now_ms;
    bool done=true;
    switch (animation.playback)
    {
        case RUNNING:
            done=reduce_motion || animation.config.is_settled(staged.state,animation.target,animation.epsilon)!;
            if (done) staged.state={animation.target,0};
        case PAUSED: done=true;
        case STOPPED: staged.state.velocity=0;
        case COMPLETED: staged.state={animation.target,0};
        case CANCELLED: staged.state={staged.initial,0};
    }
    *self=staged; return {staged.state,!done};
}
fn AnimationPhase phase(float value) => {value};
fn AnimationPhase phase_bool(bool value) => {value ? 1 : 0};
fn AnimationPhase? AnimationPhase.clamp(self,float first=0,float second=1)
{
    if (!math::is_finite(self.value) || !math::is_finite(first) || !math::is_finite(second)) return INVALID_SPRING~;
    float lo=first<second ? first : second; float hi=first>second ? first : second;
    return {self.value<lo ? lo : self.value>hi ? hi : self.value};
}
fn float? AnimationPhase.interpolate(self,float from,float to)
{
    if (!math::is_finite(self.value) || !math::is_finite(from) || !math::is_finite(to)) return INVALID_SPRING~;
    float value=from+(to-from)*self.value;
    if (!math::is_finite(value)) return INVALID_SPRING~;
    return value;
}
fn float? AnimationPhase.interpolate_clamped(self,float from,float to) => self.clamp()!.interpolate(from,to)!;
fn float? AnimationPhase.interpolate_between(self,float start,float end,float from,float to,bool clamped=false)
{
    if (!math::is_finite(start) || !math::is_finite(end)) return INVALID_SPRING~;
    AnimationPhase normalized={start==end ? (self.value<start ? 0 : 1) : (self.value-start)/(end-start)};
    if (!math::is_finite(self.value)) return INVALID_SPRING~;
    return clamped ? normalized.interpolate_clamped(from,to)! : normalized.interpolate(from,to)!;
}
