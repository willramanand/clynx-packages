// Analytic damped-oscillator propagation adapted from pinned GPUI spring.rs,
// Zed Industries, Apache-2.0. Every output is checked before publication.
module ui::animation;
import std::math;
fn SpringMatrix? SpringConfig.propagator(self,float seconds)
{
    SpringParameters p=self.canonical()!;
    if (!math::is_finite(seconds) || seconds<0) return INVALID_SPRING~;
    float w=p.frequency; float z=p.ratio; SpringMatrix result;
    if (z<1-SPRING_CRITICAL_TOLERANCE)
    {
        float decay=z*w; float wd=w*math::sqrt(1-z*z);
        float exponential=math::exp(-decay*seconds);
        float sine=math::sin(wd*seconds)/wd; float cosine=math::cos(wd*seconds);
        result={exponential*(cosine+decay*sine),exponential*sine,-exponential*w*w*sine,exponential*(cosine-decay*sine)};
    }
    else if (z>1+SPRING_CRITICAL_TOLERANCE)
    {
        float sum=z+math::sqrt(z*z-1); float slow=-w/sum; float fast=-w*sum;
        float denominator=slow-fast; float se=math::exp(slow*seconds); float fe=math::exp(fast*seconds);
        result={(-fast*se+slow*fe)/denominator,(se-fe)/denominator,slow*fast*(fe-se)/denominator,(slow*se-fast*fe)/denominator};
    }
    else
    {
        float exponential=math::exp(-w*seconds);
        result={exponential*(1+w*seconds),exponential*seconds,-exponential*w*w*seconds,exponential*(1-w*seconds)};
    }
    if (!math::is_finite(result.a) || !math::is_finite(result.b) || !math::is_finite(result.c) || !math::is_finite(result.d)) return INVALID_SPRING~;
    return result;
}
fn SpringState? SpringConfig.step(self,SpringState state,float target,float seconds)
{
    if (!spring_state_valid(state) || !math::is_finite(target)) return INVALID_SPRING~;
    SpringMatrix matrix=self.propagator(seconds)!; float displacement=state.position-target;
    SpringState result={target+matrix.a*displacement+matrix.b*state.velocity,matrix.c*displacement+matrix.d*state.velocity};
    if (!spring_state_valid(result)) return INVALID_SPRING~;
    return result;
}
fn SpringState? SpringConfig.step_ramp(self,SpringState state,float target,float velocity,float seconds)
{
    SpringParameters p=self.canonical()!;
    if (!spring_state_valid(state) || !math::is_finite(target) || !math::is_finite(velocity)) return INVALID_SPRING~;
    SpringMatrix matrix=self.propagator(seconds)!;
    float lag=-2*p.ratio*velocity/p.frequency;
    float displacement=state.position-target-lag; float relative_velocity=state.velocity-velocity;
    SpringState result={target+velocity*seconds+lag+matrix.a*displacement+matrix.b*relative_velocity,velocity+matrix.c*displacement+matrix.d*relative_velocity};
    if (!spring_state_valid(result)) return INVALID_SPRING~;
    return result;
}
fn bool? SpringConfig.is_settled(self,SpringState state,float target,float epsilon)
{
    SpringParameters p=self.canonical()!;
    if (!spring_state_valid(state) || !math::is_finite(target) || !math::is_finite(epsilon) || epsilon<0) return INVALID_SPRING~;
    return math::abs(state.position-target)<=epsilon && math::abs(state.velocity)<=epsilon*p.frequency;
}
