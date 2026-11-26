// Selected easing formulas: pinned GPUI elements/animation.rs:487-543,
// Zed Industries, Apache-2.0. Checked copied C3 policy is original.
module ui::animation;
import std::math;
excuse { INVALID_ANIMATION, INVALID_EASING, INVALID_ANIMATION_CLOCK, TIMELINE_UNINITIALIZED }
enum EasingKind : uint { LINEAR, QUADRATIC, EASE_IN_OUT, EASE_OUT_QUINT, PULSATE, CUSTOM }
alias EasingFunction=fn float(float normalized);
struct Easing { EasingKind kind; float minimum,maximum; EasingFunction custom; bool bounced; }
fn Easing linear() => {};
fn Easing quadratic() => {.kind=EasingKind.QUADRATIC};
fn Easing ease_in_out() => {.kind=EasingKind.EASE_IN_OUT};
fn Easing ease_out_quint() => {.kind=EasingKind.EASE_OUT_QUINT};
fn Easing? pulsating_between(float minimum,float maximum)
{
    if (!math::is_finite(minimum) || !math::is_finite(maximum) || !math::is_finite(maximum-minimum)) return INVALID_EASING~;
    return {.kind=EasingKind.PULSATE,.minimum=minimum,.maximum=maximum};
}
fn Easing? custom_easing(EasingFunction function)
{ if (!function) return INVALID_EASING~; return {.kind=EasingKind.CUSTOM,.custom=function}; }
fn Easing? Easing.canonical(self)
{
    if ((uint)self.kind>5) return INVALID_EASING~;
    Easing result={.kind=self.kind,.bounced=self.bounced};
    if (self.kind==EasingKind.PULSATE) { result=pulsating_between(self.minimum,self.maximum)!; result.bounced=self.bounced; }
    if (self.kind==EasingKind.CUSTOM) { result=custom_easing(self.custom)!; result.bounced=self.bounced; }
    return result;
}
fn Easing? bounce(Easing base)
{ base=base.canonical()!; if (base.bounced) return INVALID_EASING~; base.bounced=true; return base; }
fn float? Easing.apply(self,float normalized)
{
    self=self.canonical()!;
    if (!math::is_finite(normalized) || normalized<0 || normalized>1) return INVALID_EASING~;
    float delta=self.bounced ? (normalized<0.5f ? normalized*2 : (1-normalized)*2) : normalized;
    float value;
    switch (self.kind)
    {
        case LINEAR: value=delta;
        case QUADRATIC: value=delta*delta;
        case EASE_IN_OUT:
            if (delta<0.5f) { value=2*delta*delta; }
            else { float remaining=-2*delta+2; value=1-remaining*remaining/2; }
        case EASE_OUT_QUINT: float remaining=1-delta; value=1-remaining*remaining*remaining*remaining*remaining;
        case PULSATE: float sine=math::sin(delta*2*3.14159265358979323846f); value=self.minimum+((sine*sine*sine+sine)/2+1)/2*(self.maximum-self.minimum);
        case CUSTOM: value=self.custom(delta);
    }
    if (!math::is_finite(value)) return INVALID_EASING~;
    return value;
}
