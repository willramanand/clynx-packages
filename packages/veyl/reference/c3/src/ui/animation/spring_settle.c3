// Conservative envelope search adapted from GPUI spring.rs, Zed Industries,
// Apache-2.0. Infinite duration is an explicit copied C3 value.
module ui::animation;
import std::math;
struct SpringEnvelope @private { float p0,p1,v0,v1,slow,fast; bool critical; }
fn bool envelope_below(SpringEnvelope e,float seconds,float position,float velocity) @private
{
    float p; float v;
    if (e.critical)
    {
        float decay=math::exp(e.slow*seconds);
        p=(e.p0+e.p1*seconds)*decay; v=(e.v0+e.v1*seconds)*decay;
    }
    else
    {
        float slow=math::exp(e.slow*seconds); float fast=math::exp(e.fast*seconds);
        p=e.p0*slow+e.p1*fast; v=e.v0*slow+e.v1*fast;
    }
    return math::is_finite(p) && math::is_finite(v) && p<=position && v<=velocity;
}
fn float envelope_start(float constant,float linear,float decay) @private
{ if (!linear) return 0; float value=1/decay-constant/linear; return value>0 ? value : 0; }
fn SpringDuration? SpringConfig.settle_time(self,SpringState state,float target,float epsilon)
{
    SpringParameters p=self.canonical()!;
    if (!spring_state_valid(state) || !math::is_finite(target) || !math::is_finite(epsilon)) return INVALID_SPRING~;
    float displacement=state.position-target;
    if (!displacement && !state.velocity) return {};
    if (p.ratio<=0 || epsilon<=0) return {.infinite=true};
    float w=p.frequency; float z=p.ratio; float start;
    SpringEnvelope e;
    if (z<1-SPRING_CRITICAL_TOLERANCE)
    {
        float decay=z*w; float wd=w*math::sqrt(1-z*z);
        float sine=(state.velocity+decay*displacement)/wd;
        float cosine_velocity=wd*sine-decay*displacement;
        float sine_velocity=-wd*displacement-decay*sine;
        e={.p0=math::sqrt(displacement*displacement+sine*sine),.v0=math::sqrt(cosine_velocity*cosine_velocity+sine_velocity*sine_velocity),.slow=-decay};
    }
    else if (z>1+SPRING_CRITICAL_TOLERANCE)
    {
        float sum=z+math::sqrt(z*z-1); float slow=-w/sum; float fast=-w*sum;
        float slow_coefficient=math::abs((state.velocity-fast*displacement)/(slow-fast));
        float fast_coefficient=math::abs((slow*displacement-state.velocity)/(slow-fast));
        e={slow_coefficient,fast_coefficient,math::abs(slow)*slow_coefficient,math::abs(fast)*fast_coefficient,slow,fast,false};
    }
    else
    {
        float linear=state.velocity+w*displacement;
        e={math::abs(displacement),math::abs(linear),math::abs(linear-w*displacement),w*math::abs(linear),-w,0,true};
        float a=envelope_start(e.p0,e.p1,w); float b=envelope_start(e.v0,e.v1,w); start=a>b ? a : b;
    }
    float velocity=epsilon*w;
    if (envelope_below(e,start,epsilon,velocity)) return {start,false};
    float lower=start; float upper=start>1/w ? start : 1/w;
    while (!envelope_below(e,upper,epsilon,velocity))
    {
        lower=upper; upper*=2;
        if (!math::is_finite(upper)) return {.infinite=true};
    }
    for (uint i=0;i<32;i++)
    {
        float middle=(lower+upper)/2;
        if (envelope_below(e,middle,epsilon,velocity)) { upper=middle; }
        else { lower=middle; }
    }
    return {upper,false};
}
fn SampledSpring? sampled_spring(SpringConfig config,float epsilon=0.001f)
{ return {config,config.settle_time({},1,epsilon)!}; }
fn float? SampledSpring.sample(self,float progress)
{
    if (!math::is_finite(progress)) return INVALID_SPRING~;
    (void)self.config.canonical()!;
    if (!self.duration.infinite && (!math::is_finite(self.duration.seconds) || self.duration.seconds<0)) return INVALID_SPRING~;
    if (progress<=0) return 0;
    if (progress>=1) return 1;
    if (self.duration.infinite) return INVALID_SPRING~;
    return self.config.step({},1,progress*self.duration.seconds)!.position;
}
