module spring_checks;
import ui::animation @public,std::math,std::io,libc;
alias anim=module ui::animation;
fn void check(bool value,String message)
{ if (!value) { io::eprintfn("SPRING V207 FAILED: %s",message); libc::exit(1); } }
macro bool @fault_is(#expression,fault expected)
{ if (catch error=#expression) return error==expected; return false; }
fn bool near(float a,float b,float tolerance=0.0003f) => math::abs(a-b)<=tolerance;
// Independent integration of m*x''+c*x'+k*(x-target)=0. This deliberately
// shares no propagator, exponential, damping classification or source helper.
struct Differential { double x,v; }
fn Differential derivative(Differential state,double target,double k,double c,double m)
{ return {state.v,(-c*state.v-k*(state.x-target))/m}; }
fn Differential offset(Differential state,Differential slope,double dt)
{ return {state.x+slope.x*dt,state.v+slope.v*dt}; }
fn anim::SpringState integrate(anim::SpringConfig config,anim::SpringState initial,float target,double seconds)
{
    Differential state={initial.position,initial.velocity}; double dt=seconds/4096;
    for (uint i=0;i<4096;i++)
    {
        Differential a=derivative(state,target,config.stiffness,config.damping,config.mass);
        Differential b=derivative(offset(state,a,dt/2),target,config.stiffness,config.damping,config.mass);
        Differential c=derivative(offset(state,b,dt/2),target,config.stiffness,config.damping,config.mass);
        Differential d=derivative(offset(state,c,dt),target,config.stiffness,config.damping,config.mass);
        state.x+=dt*(a.x+2*b.x+2*c.x+d.x)/6;
        state.v+=dt*(a.v+2*b.v+2*c.v+d.v)/6;
    }
    return {(float)state.x,(float)state.v};
}
fn void physics()
{
    float[6] dampings={0,4,19.99f,20,20.01f,40};
    anim::SpringState initial={-3,5};
    foreach (damping : dampings)
    {
        anim::SpringConfig config=anim::spring(100,damping);
        float[4] times={0,0.013f,0.21f,1.25f};
        foreach (seconds : times)
        {
            anim::SpringState direct=config.step(initial,7,seconds)!!;
            anim::SpringState reference=integrate(config,initial,7,seconds);
            check(near(direct.position,reference.position,0.002f) && near(direct.velocity,reference.velocity,0.003f),"Analytic step agrees with independently integrated oscillator across damping regimes");
        }
        anim::SpringState split=config.step(config.step(initial,7,0.013f)!!,7,0.021f)!!;
        anim::SpringState combined=config.step(initial,7,0.034f)!!;
        check(near(split.position,combined.position) && near(split.velocity,combined.velocity),"Frame partition preserves trajectory and velocity");
        anim::SpringMatrix matrix=config.propagator(0.034f)!!;
        check(near(matrix.a*matrix.d-matrix.b*matrix.c,math::exp(-damping*0.034f)),"Propagator determinant follows independently derived viscous decay");
        if (damping)
        {
            anim::SpringDuration duration=config.settle_time(initial,7,0.001f)!!;
            check(!duration.infinite,"Damped spring has finite conservative settlement");
            float[4] after={0,0.1f,1,10};
            foreach (extra : after) check(config.is_settled(config.step(initial,7,duration.seconds+extra)!!,7,0.0011f)!!,"Conservative envelope remains settled at and after predicted time");
        }
    }
    anim::SpringConfig config=anim::spring(100,16);
    anim::SpringState ramp=config.step_ramp({-0.48f,3},0,3,0.25f)!!;
    check(near(ramp.position,0.27f) && near(ramp.velocity,3),"Constant-velocity target preserves independently authored steady-state lag");
    check(anim::spring(100,0).settle_time({},1,0.001f)!!.infinite,"Undamped unsettled motion reports explicit infinity");
    check(!anim::spring(100,0).settle_time({1,0},1,0.001f)!!.infinite,"Already resting target has zero duration even without damping");
    check(!config.is_settled({1,1},1,0.01f)!!,"Settlement checks velocity as well as displacement");
    anim::SampledSpring sampled=anim::sampled_spring(anim::spring(100,4))!!;
    check(sampled.sample(-1)!!==0 && sampled.sample(2)!!==1,"Sampled duration adapter uses exact endpoint policy");
    bool overshot;
    for (uint i=1;i<100;i++) if (sampled.sample((float)i/100)!!>1) overshot=true;
    check(overshot,"Underdamped sampled easing preserves overshoot");
}
fn void playback()
{
    anim::SpringAnimation descriptor=anim::spring_animation(anim::spring(100,10),1).from(0);
    anim::SpringMotion motion; motion.init(descriptor,100)!!;
    anim::SpringSample sample=motion.sample(descriptor,116)!!;
    check(sample.needs_frame && sample.state.position>0 && sample.state.velocity>0,"Explicit initial spring animates toward target");
    anim::SpringState before=sample.state;
    sample=motion.sample(descriptor.with_playback(anim::SpringPlayback.PAUSED),200)!!;
    check(!sample.needs_frame && sample.state.position==before.position && sample.state.velocity==before.velocity,"Pause preserves both position and velocity without frame demand");
    sample=motion.sample(descriptor.with_playback(anim::SpringPlayback.STOPPED),300)!!;
    check(!sample.needs_frame && sample.state.position==before.position && sample.state.velocity==0,"Stop preserves position and discards velocity");
    sample=motion.sample(descriptor.with_playback(anim::SpringPlayback.COMPLETED),400)!!;
    check(!sample.needs_frame && sample.state.position==1 && sample.state.velocity==0,"Complete snaps to latest target");
    sample=motion.sample(descriptor.with_playback(anim::SpringPlayback.CANCELLED),500)!!;
    check(!sample.needs_frame && sample.state.position==0,"Cancel returns to original mount coordinate");
    sample=motion.sample(descriptor,516,true)!!;
    check(!sample.needs_frame && sample.state.position==1,"Reduced motion resolves static target without frame demand");
    descriptor.target=2;
    sample=motion.sample(descriptor,532)!!;
    check(sample.needs_frame && sample.state.position==1,"Retarget commits new destination after integrating previous target");
    sample=motion.sample(descriptor,548)!!;
    check(sample.state.position>1 && sample.state.velocity>0,"Following frame advances retargeted spring");
    before=motion.state;
    check(@fault_is(motion.sample(descriptor,547),anim::INVALID_ANIMATION_CLOCK) && motion.state.position==before.position && motion.last_ms==548,"Clock failure leaves state and timestamp unchanged");
    descriptor.config.mass=0;
    check(@fault_is(motion.sample(descriptor,564),anim::INVALID_SPRING) && motion.state.position==before.position && motion.last_ms==548,"Invalid replacement config preserves committed spring");
    anim::SpringMotion mounted; mounted.init(anim::spring_animation(anim::spring(100,10),12),0)!!;
    check(!mounted.sample(anim::spring_animation(anim::spring(100,10),12),16)!!.needs_frame,"Spring without explicit initial mounts at rest on target");
}
fn void run()
{
    physics(); playback();
    check(anim::phase(1.5f).interpolate_between(1,2,10,20)!!==15,"Phase maps arbitrary interval");
    check(anim::phase(3.5f).interpolate_between(2,3,10,20)!!==25,"Unclamped phase preserves extrapolation");
    check(anim::phase(1.5f).interpolate_between(2,3,10,20,true)!!==10,"Clamped phase respects interval endpoints");
    check(anim::phase(2).interpolate_between(2,2,10,20)!!==20 && anim::phase(1).interpolate_between(2,2,10,20)!!==10,"Degenerate interval uses source endpoint boundary");
    check(anim::phase(1.5f).clamp(2,1)!!.value==1.5f && anim::phase_bool(true).value==1,"Reversed clamp bounds and boolean phase remain copied values");
    float nan=bitcast(0x7fc00000U,float);
    check(@fault_is(anim::spring(0,1).canonical(),anim::INVALID_SPRING) && @fault_is(anim::spring(1,-1).canonical(),anim::INVALID_SPRING),"Invalid physical parameters reject before propagation");
    check(@fault_is(anim::spring(100,10).step({},1,-1),anim::INVALID_SPRING) && @fault_is(anim::spring(100,10).step({},nan,1),anim::INVALID_SPRING),"Nonfinite targets and negative time reject in optimized builds");
    io::printn("Spring V207 passed: independent ODE integration, damping regimes, conservative settling, ramp/retarget/playback/reduced motion, phase geometry and atomic admission");
}
