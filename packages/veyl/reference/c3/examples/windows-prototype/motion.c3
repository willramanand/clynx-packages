// Finite app-owned transitions over the shared Timeline/frame scheduler. The
// callback borrows the address-stable Session; dispose cancels it before any
// Session-owned tree/entity/App storage is released. Assignment retains nothing.
module waypoint;
import gpui, gpui::frame, ui, ui::animation, std::math;
import image,platform::windowing,std::io;
alias animation=module ui::animation;
struct MotionChannel
{
    animation::Timeline timeline;
    float[8] value,from,target;
    uint count; bool active;
}
struct Motion
{
    MotionChannel navigation,selection,progress;
    gpui::FrameHandle request;
    uint callbacks,cancellations;
}
struct MotionCapture { Session* session; }
ulong headless_time=100;
fn ulong deterministic_clock() => headless_time;
fn ui::Color motion_color(ui::Color from,ui::Color to,float amount)
{
    if(amount<=0)return from; if(amount>=1)return to;
    return {from.r+(to.r-from.r)*amount,from.g+(to.g-from.g)*amount,from.b+(to.b-from.b)*amount,from.a+(to.a-from.a)*amount};
}
fn void Motion.init(&self,Model value)
{
    self.navigation.count=4;self.selection.count=8;self.progress.count=1;
    self.navigation.value[(uint)value.screen]=1;
    self.selection.value[value.selected]=1;self.progress.value[0]=(float)value.progress/100;
    self.navigation.target=self.navigation.value;self.selection.target=self.selection.value;self.progress.target=self.progress.value;
}
fn bool Motion.active(&self) => self.navigation.active || self.selection.active || self.progress.active;
fn bool same_motion(float[8] a,float[8] b)
{ foreach(i,value:a)if(value!=b[i])return false;return true; }
fn void? MotionChannel.retarget(&self,float[8] target,ulong duration,ulong now,ulong epoch,bool reduced)
{
    if(same_motion(self.target,target) && !reduced)return;
    self.target=target;
    if(reduced){self.value=target;self.active=false;return;}
    self.from=self.value;self.active=false;
    foreach(i,value:self.value[:self.count])if(value!=target[i])self.active=true;
    if(!self.active)return;
    animation::Animation[1] stages={animation::animation(duration).with_easing(animation::ease_out_quint())!};
    self.timeline.init(stages[..],now,epoch)!;
}
fn void? MotionChannel.advance(&self,ulong now,bool reduced)
{
    if(!self.active)return;
    animation::Sample sample=self.timeline.sample(now,reduced)!;
    foreach(i,&value:self.value[:self.count])*value=self.from[i]+(self.target[i]-self.from[i])*sample.value;
    if(sample.done || reduced){self.value=self.target;self.active=false;}
}
fn void? advance_motion(gpui::frame::View{MotionCapture} capture,gpui::App* app,gpui::FrameTick tick)
{
    Session* session=capture.read()!.session;
    // The running key is no longer needed. A successor is separately admitted.
    session.motion.request={};session.motion.callbacks++;
    session.motion.navigation.advance(tick.now_ms,tick.reduce_motion)!;
    session.motion.selection.advance(tick.now_ms,tick.reduce_motion)!;
    session.motion.progress.advance(tick.now_ms,tick.reduce_motion)!;
    app.invalidate()!;
    if(session.motion.active())session.motion.request=gpui::frame::schedule{MotionCapture}(app.frame_scheduler()!,{session},&advance_motion)!;
}
fn void? Session.sync_motion(&self,Model value)
{
    gpui::FrameScheduler scheduler=self.app.frame_scheduler()!;
    scheduler.set_reduce_motion(value.reduced_motion)!;
    ulong now=self.app.now()!;ulong epoch=scheduler.epoch_ms()!;
    float[8] nav;nav[(uint)value.screen]=1;
    float[8] selected;selected[value.selected]=1;
    float[8] progress;progress[0]=(float)value.progress/100;
    bool changed=!same_motion(self.motion.navigation.target,nav) || !same_motion(self.motion.selection.target,selected) || !same_motion(self.motion.progress.target,progress);
    if((changed || value.reduced_motion) && self.motion.request.app)
    { self.motion.cancellations++;self.motion.request.cancel()!; }
    self.motion.navigation.retarget(nav,180,now,epoch,value.reduced_motion)!;
    self.motion.selection.retarget(selected,180,now,epoch,value.reduced_motion)!;
    self.motion.progress.retarget(progress,120,now,epoch,value.reduced_motion || !value.running)!;
    if(!self.motion.active())
    {
        if(self.motion.request.app){self.motion.cancellations++;self.motion.request.cancel()!;}
        return;
    }
    if(!self.motion.request.app)self.motion.request=gpui::frame::schedule{MotionCapture}(scheduler,{self},&advance_motion)!;
}
fn void? Session.presented(&self,bool success)
{
    // Production Host.draw delivers presentation callbacks itself. Headless
    // motion checks supply copied presentation success/failure here.
    if(success)(void)self.app.frame_scheduler()!.presented()!;
}
fn void? Session.check_motion(&self)
{
    Model initial=self.model.read(&self.app)!;
    if(initial.reduced_motion)self.action(CHANGE_MOTION)!;
    (void)self.refresh()!;
    uint callbacks=self.motion.callbacks;
    self.action(NAV_LIBRARY)!;(void)self.refresh()!;
    ensure(self.motion.navigation.active && self.motion.request.app,"Navigation starts one finite shared-scheduler transition");
    float start=self.motion.navigation.value[1];
    headless_time+=90;(void)self.refresh()!;
    ensure(self.motion.request.status()!.phase==gpui::FramePhase.READY && self.motion.callbacks==callbacks,"Deadline readiness does not deliver animation before presentation");
    self.presented(false)!;
    ensure(self.motion.callbacks==callbacks && self.motion.navigation.value[1]==start && self.app.wait_ms()! == uint::max,"Failed/absent presentation preserves pending animation without an idle spin");
    self.presented(true)!;(void)self.refresh()!;
    ensure(self.motion.callbacks==callbacks+1 && self.motion.navigation.value[1]>start && self.motion.navigation.value[1]<1,"Successful presentation interpolates the production navigation colors");
    headless_time+=107;(void)self.refresh()!;self.presented(true)!;(void)self.refresh()!;
    ensure(!self.motion.active() && !self.motion.request.app && self.motion.navigation.value[1]==1,"Finite transition reaches the exact endpoint and releases frame demand");
    ensure(self.app.wait_ms()! == uint::max && !self.app.needs_work()!,"Completed animation returns the real App loop to indefinite idle wait");
    uint frames=self.frames;ensure(!self.refresh()! && self.frames==frames,"Idle refresh does not produce perpetual animation frames");
    uint cancellations=self.motion.cancellations;callbacks=self.motion.callbacks;
    self.action((ui::Action)(ITEM_ACTION+4))!;
    self.action((ui::Action)(ITEM_ACTION+5))!;
    ensure(self.motion.cancellations>cancellations && self.motion.selection.target[5]==1 && self.motion.selection.target[4]==0,"Rapid selection replaces pending demand and targets the latest real model selection");
    self.action(CHANGE_MOTION)!;(void)self.refresh()!;
    ensure(!self.motion.active() && !self.motion.request.app && self.motion.selection.value[5]==1,"Reduced motion cancels pending interpolation and paints the static endpoint");
    headless_time+=500;(void)self.refresh()!;self.presented(true)!;(void)self.refresh()!;
    ensure(self.motion.callbacks==callbacks && self.app.wait_ms()! == uint::max,"Cancelled/reduced transitions never deliver stale callbacks or leave periodic timers");
}
fn void? motion_cleanup_check()
{
    Session* probe=mem::new(Session);defer mem::free(probe);
    probe.init(true)!;defer probe.dispose();
    probe.action(NAV_LIBRARY)!;
    gpui::FrameHandle borrowed=probe.motion.request;
    ensure(borrowed.app!=null,"Cleanup probe owns a real pending callback borrowing its Session");
    probe.dispose();
    if(catch error=borrowed.status()) { ensure(error==gpui::APP_CLOSED,"Closed App rejects pending callback keys after checked cleanup"); }
    else { ensure(false,"Pending frame callback must not survive Session cleanup"); }
}
// Preview playback shares the existing presentation-gated scheduler. It holds
// no timer while hidden, paused or reduced, and Session cancels before teardown.
fn bool? Session.preview_visible(&self,Model value)
{
    if(!value.preview || value.screen!=Screen.OVERVIEW)return false;
    if(!self.window.registry)return false;
    platform::windowing::State state=self.desktop.window_state(self.window)!;
    // Pinned GPUI img.rs suspends animation in inactive windows as well.
    return state.visible && state.active && !state.minimized;
}
fn void? advance_preview(gpui::frame::View{MotionCapture} capture,gpui::App* app,gpui::FrameTick tick)
{
    Session* session=capture.read()!.session;session.preview_request={};session.preview_callbacks++;
    Model value=session.model.read(app)!;
    session.preview_step=session.preview_player.sample(session.preview_art,tick.now_ms,tick.reduce_motion || value.reduced_motion,!session.preview_visible(value)!)!;
    if(session.preview_step.changed)app.invalidate()!;
    if(session.preview_step.active)session.preview_request=gpui::frame::schedule{MotionCapture}(app.frame_scheduler()!,{session},&advance_preview,session.preview_step.wait_ms)!;
}
fn void? Session.sync_preview(&self,Model value)
{
    if(!self.preview_art.registry)return;
    gpui::FrameScheduler scheduler=self.app.frame_scheduler()!;
    bool reduced=value.reduced_motion || scheduler.reduce_motion()!;
    bool paused=!self.preview_visible(value)!;
    if(paused || reduced)
    {
        if(self.preview_request.app)self.preview_request.dispose();
        self.preview_step=self.preview_player.sample(self.preview_art,self.app.now()!,reduced,paused)!;
        return;
    }
    if(!self.preview_step.active)self.preview_step=self.preview_player.sample(self.preview_art,self.app.now()!)!;
    if(!self.preview_request.app)self.preview_request=gpui::frame::schedule{MotionCapture}(scheduler,{self},&advance_preview,self.preview_step.wait_ms)!;
}
fn void? animation_preview_check()
{
    Session* probe=mem::new(Session);defer mem::free(probe);probe.init(true)!;defer probe.dispose();
    Model value=probe.model.read(&probe.app)!;value.preview=true;value.reduced_motion=false;value.screen=Screen.OVERVIEW;
    probe.publish(value)!;(void)probe.refresh()!;
    ensure(probe.preview_request.app!=null && probe.preview_step.frame==0,"Visible preview schedules the first decoded frame delay");
    headless_time+=20;(void)probe.refresh()!;probe.presented(false)!;
    ensure(probe.preview_callbacks==0 && probe.preview_step.frame==0,"Unsuccessful presentation cannot advance animated assets");
    probe.presented(true)!;(void)probe.refresh()!;
    ensure(probe.preview_callbacks==1 && probe.preview_step.frame==1,"Accepted presentation advances the production decoded image");
    probe.action(CHANGE_MOTION)!;(void)probe.refresh()!;
    ensure(!probe.preview_request.app && probe.preview_step.frame==1,"Reduced motion freezes the current preview frame");
    headless_time+=500;(void)probe.refresh()!;probe.presented(true)!;
    ensure(probe.preview_callbacks==1 && probe.app.wait_ms()! == uint::max,"Reduced animation leaves no recurring timer or idle frame demand");
    probe.action(CHANGE_MOTION)!;
    ensure(probe.preview_request.app!=null,"Disabling reduced motion resumes image playback");
    probe.test_desktop.targets[0].inactive=true;(void)probe.refresh()!;
    ensure(!probe.preview_request.app && !probe.preview_step.active,"Losing native activation cancels the preview timer without changing screens");
    uint callbacks=probe.preview_callbacks;uint frame=probe.preview_step.frame;
    headless_time+=500;(void)probe.refresh()!;probe.presented(true)!;
    ensure(probe.preview_callbacks==callbacks && probe.preview_step.frame==frame && probe.app.wait_ms()! == uint::max,"Inactive visible preview neither advances nor leaves recurring frame demand");
    probe.test_desktop.targets[0].inactive=false;(void)probe.refresh()!;
    ensure(probe.preview_request.app!=null && probe.preview_step.frame==frame,"Reactivation resumes from the frozen frame with a fresh time baseline");
    headless_time+=1;(void)probe.refresh()!;probe.presented(true)!;
    ensure(probe.preview_callbacks==callbacks && probe.preview_step.frame==frame,"Inactive elapsed time does not fast-forward playback after activation");
    probe.action(NAV_LIBRARY)!;
    ensure(!probe.preview_request.app,"Navigating away cancels hidden preview playback");
    value=probe.model.read(&probe.app)!;value.screen=Screen.OVERVIEW;probe.publish(value)!;
    gpui::FrameHandle borrowed=probe.preview_request;ensure(borrowed.app!=null,"Close probe owns a pending animation capture");probe.dispose();
    if(catch error=borrowed.status()){ensure(error==gpui::APP_CLOSED,"Animation callback keys retire with the application");}else{ensure(false,"Animation callback must not survive teardown");}
    io::printn("Workbench animated preview passed: decoded frames, accepted presentation, reduced-motion freeze, hidden cancellation, idle wait and teardown.");
}
