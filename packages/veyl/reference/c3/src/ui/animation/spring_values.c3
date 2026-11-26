// Adapted from Zed Industries GPUI spring.rs (Apache-2.0), pinned
// f0d896f2c18a543335eb155f729d36b624695591. Checked C3 admission and
// explicit finite/infinite seconds values are adaptations; no native ABI.
module ui::animation;
import std::math;
excuse { INVALID_SPRING }
const SPRING_CRITICAL_TOLERANCE=0.0001f;
struct SpringConfig { float stiffness,damping,mass; }
struct SpringParameters { float frequency,ratio; }
struct SpringState { float position,velocity; }
struct SpringMatrix { float a,b,c,d; }
struct SpringDuration { float seconds; bool infinite; }
enum SpringPlayback : uint { RUNNING, PAUSED, STOPPED, COMPLETED, CANCELLED }
struct SpringAnimation
{
    SpringConfig config; float target,epsilon,initial;
    SpringPlayback playback; bool has_initial;
}
struct SpringMotion
{
    SpringAnimation animation; SpringState state; float initial;
    ulong last_ms; bool initialized;
}
struct SpringSample { SpringState state; bool needs_frame; }
struct SampledSpring { SpringConfig config; SpringDuration duration; }
struct AnimationPhase { float value; }
fn SpringConfig spring(float stiffness,float damping,float mass=1) => {stiffness,damping,mass};
fn SpringParameters? SpringConfig.canonical(self)
{
    if (!math::is_finite(self.stiffness) || self.stiffness<=0 ||
        !math::is_finite(self.damping) || self.damping<0 || !math::is_finite(self.mass) || self.mass<=0) return INVALID_SPRING~;
    float frequency=math::sqrt(self.stiffness/self.mass);
    float divisor=2*math::sqrt(self.stiffness*self.mass);
    float ratio=self.damping/divisor;
    if (!math::is_finite(frequency) || frequency<=0 || !math::is_finite(divisor) || divisor<=0 || !math::is_finite(ratio)) return INVALID_SPRING~;
    return {frequency,ratio};
}
fn bool spring_state_valid(SpringState state) @private => math::is_finite(state.position) && math::is_finite(state.velocity);
fn SpringAnimation spring_animation(SpringConfig config,float target) => {.config=config,.target=target,.epsilon=0.001f};
fn SpringAnimation SpringAnimation.from(self,float initial) { self.initial=initial; self.has_initial=true; return self; }
fn SpringAnimation SpringAnimation.with_epsilon(self,float epsilon) { self.epsilon=epsilon; return self; }
fn SpringAnimation SpringAnimation.with_playback(self,SpringPlayback playback) { self.playback=playback; return self; }
fn SpringAnimation? SpringAnimation.canonical(self)
{
    (void)self.config.canonical()!;
    if (!math::is_finite(self.target) || !math::is_finite(self.epsilon) || self.epsilon<0 ||
        (self.has_initial && !math::is_finite(self.initial)) || (uint)self.playback>4) return INVALID_SPRING~;
    if (!self.has_initial) self.initial=0;
    return self;
}
