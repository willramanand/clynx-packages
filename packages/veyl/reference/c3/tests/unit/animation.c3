module animation_checks;
import ui::animation, std::math, std::io, libc;
alias anim=module ui::animation;
fn void check(bool condition,String message)
{ if (!condition) { io::eprintfn("ANIMATION V202 FAILED: %s",message); libc::exit(1); } }
macro bool @fault_is(#expression,fault expected)
{ if (catch err=#expression) return err==expected; return false; }
fn bool near(float a,float b) => math::abs(a-b)<0.00001f;
fn float overshoot(float value) => value*2;
fn float invalid(float value) => bitcast(0x7fc00000U,float);
fn void run()
{
    check(anim::linear().apply(0.25f)!!==0.25f && anim::quadratic().apply(0.5f)!!==0.25f,"Source linear and quadratic formulas match authored samples");
    check(anim::ease_in_out().apply(0.25f)!!==0.125f && anim::ease_in_out().apply(0.75f)!!==0.875f && anim::ease_out_quint().apply(0.5f)!!==0.96875f,"Source in-out/quint interpolation uses exact authored fractions");
    anim::Easing bounced=anim::bounce(anim::quadratic())!!;
    check(bounced.apply(0.25f)!!==0.25f && bounced.apply(0.75f)!!==0.25f && bounced.apply(1)!!==0,"Bounce applies its base in forward/reverse directions");
    anim::Easing breathing=anim::pulsating_between(0.1f,0.8f)!!;
    check(near(breathing.apply(0)!!,0.45f) && near(breathing.apply(0.25f)!!,0.8f) && near(breathing.apply(0.75f)!!,0.1f),"Source sine+cubic breathing maps authored min/max without replacing easing");
    check(anim::custom_easing(&overshoot)!!.apply(0.75f)!!==1.5f && @fault_is(anim::custom_easing(&invalid)!!.apply(0.5f),anim::INVALID_EASING),"Finite custom easing may overshoot; nonfinite output faults");
    check(@fault_is(anim::linear().apply(-1),anim::INVALID_EASING) && @fault_is(anim::pulsating_between(float::max,-float::max),anim::INVALID_EASING),"Invalid normalized phase and overflowing range reject explicitly");
    anim::Timeline line; anim::Animation[1] one={anim::animation(100)};
    line.init(one[..],10)!!;
    check(line.sample(10)!!.phase==0 && line.sample(110)!!.phase==1 && line.last.needs_frame,"Exact duration remains the source endpoint frame before strict greater-than completion");
    check(line.sample(111)!!.done && !line.last.needs_frame && !line.last.wait_ms,"One-shot stops requesting frames only after duration");
    one[0]=one[0].repeat(); line.init(one[..],10)!!;
    check(line.sample(110)!!.phase==1 && near(line.sample(111)!!.phase,0.01f),"Unsynced repeat emits exact1 then wraps with integer modulo");
    one[0]=anim::animation(100).repeat_synced(); line.init(one[..],110,10)!!;
    check(line.sample(110)!!.phase==0 && near(line.sample(135)!!.phase,0.25f),"Synced repeat uses shared integer epoch modulo before float conversion");
    ulong huge=1000000000000000000; line.init(one[..],huge,0)!!;
    check(near(line.sample(huge+25)!!.phase,0.25f),"Integer modulo preserves small phase at a large shared-clock epoch");
    anim::Animation[2] sequence={anim::animation(100),anim::animation(200)}; line.init(sequence[..],0)!!;
    anim::Sample first=line.sample(500)!!;
    check(first.stage==0 && first.phase==1 && !first.done && line.index==1 && line.start_ms==500 && line.sample(500)!!.phase==0,"Sequence advances once and discards overshoot like source element state");
    check(line.sample(501,true)!!.stage==1 && line.last.phase==1 && line.last.done && !line.last.needs_frame,"Reduced motion renders last oneshot endpoint with no new frame request");
    sequence[1]=sequence[1].repeat(); line.init(sequence[..],0)!!;
    check(line.sample(10,true)!!.phase==0 && line.last.stage==1 && !line.last.needs_frame,"Reduced motion repeating final stage uses static start state");
    one[0]=anim::animation(0); line.init(one[..],0)!!;
    check(line.sample(0)!!.phase==1 && line.last.done,"Zero-duration one-shot has a finite immediate endpoint policy");
    one[0]=one[0].repeat(); line.init(one[..],0)!!;
    check(line.sample(0)!!.phase==0 && line.last.done && !line.last.needs_frame,"Zero-duration repeat is a finite static start, not a busy loop");
    one[0]=anim::animation(100).with_max_fps(30); line.init(one[..],0)!!;
    check(line.sample(1)!!.wait_ms==34,"Fractional frame cap rounds up in the millisecond fallback clock");
    one[0]=one[0].with_max_fps(bitcast(0x7fc00000U,float)); line.init(one[..],0)!!;
    check(line.sample(1)!!.wait_ms==16,"Invalid max_fps is ignored as in source");
    anim::Timeline saved=line;
    check(@fault_is(line.sample(0),anim::INVALID_ANIMATION_CLOCK) && line.last_ms==saved.last_ms,"Backward clock leaves timeline state unchanged");
    line.cancel()!!; check(!line.sample(10)!!.needs_frame,"Explicit cancellation stops further frame demand");
    io::printn("Animation V202 passed: source easing/overshoot/bounce/breathing, strict boundary/sequence/integer sync, finite zero-duration, reduced motion, frame cap and atomic clock checks");
}
