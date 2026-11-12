// Real App/Host/retained-view integration with an in-memory driver only.
// No native target, timer sleep, OS preferences or desktop input are used.
module frame_scheduler_probe_checks;
import gpui, gpui::frame, gpui::entity, gpui::desktop @public;
import ui::animation, ui::view, ui::views, ui::windows @public;
import desktop_checks, animation_checks, std::io;
alias anim=module ui::animation;
alias checks=module animation_checks;
alias host=module gpui::desktop;
alias windows=module ui::windows;
alias Model=desktop_checks::Model;
alias Item=entity::Entity{Model};
alias Context=entity::Context{Model};
ulong clock_ms;
uint delivered; float[8] values;
fn ulong clock() => clock_ms;
struct Motion { anim::Timeline timeline; Item model; }
fn void Motion.dispose(&self) { if (self.model.store) self.model.release()!!; }
alias View=frame::View{Motion};
fn void? animate(View capture,gpui::App* app,gpui::FrameTick tick)
{
    Motion state=capture.take_state()!; defer state.dispose();
    anim::Sample sample=state.timeline.sample(tick.now_ms,tick.reduce_motion)!;
    values[delivered++]=sample.value;
    state.model.@update(app; Context context)
    { context.set({12+(uint)(36*sample.value)})!; context.notify()!; }!;
    if (sample.needs_frame)
    {
        gpui::FrameHandle next=frame::adopt{Motion}(app.frame_scheduler()!,&state,&animate,sample.wait_ms)!;
        next.detach()!;
    }
}
fn Motion? motion(Item model,gpui::FrameScheduler scheduler,ulong start)
{
    Motion result; anim::Animation[1] stages={anim::animation(48)};
    result.timeline.init(stages[..],start,scheduler.epoch_ms()!)!;
    result.model=model.clone()!; return result;
}
fn void run() @noinline
{
    clock_ms=100; delivered=0; values={};
    gpui::App* app=mem::new(gpui::App); defer mem::free(app); app.init(&clock)!!;
    entity::Store{Model} store; store.init(app)!!;
    views::Registry erased; erased.init(app)!!;
    Item model=store.new({12})!!; Item live=model.clone()!!;
    view::View{Model} root=view::adopt{Model}(app,&model,&desktop_checks::render)!!;
    views::AnyView prepared=view::erase{Model}(&erased,&root)!!;
    host::Host desktop; desktop_checks::Trace* trace=mem::new(desktop_checks::Trace); defer mem::free(trace); trace.host=&desktop;
    host::init_driver(&desktop,app,desktop_checks::ops(trace))!!;
    windows::AnyWindowHandle window=desktop.open(&prepared,"Headless animation",100,80)!!;
    checks::check(desktop.draw()!!==1 && trace.terminals[0].last_height==12,"Initial retained view reaches the fake presentation driver");
    gpui::FrameScheduler scheduler=app.frame_scheduler()!!;
    Motion start=motion(live,scheduler,clock_ms)!!;
    gpui::FrameHandle first=frame::adopt{Motion}(scheduler,&start,&animate)!!;
    clock_ms=116; (void)app.flush()!!;
    window.set_bounds({0,0,0,0})!!;
    checks::check(desktop.draw()!!==0 && !delivered && first.status()!!.phase==gpui::FramePhase.READY && app.wait_ms()!!==uint::max,"Zero-size Host skips callback delivery and settles without a ready-frame spin");
    window.set_bounds({0,0,100,80})!!; trace.terminals[0].skip_draw=true;
    checks::check(desktop.draw()!!==0 && !delivered,"False private presentation cannot deliver a ready animation callback");
    trace.terminals[0].skip_draw=false; trace.terminals[0].fail_draw=true;
    checks::check(checks::@fault_is(desktop.draw(),desktop_checks::DRAW_FAILED) && !delivered,"Faulted presentation preserves ready callback for a successful retry");
    trace.terminals[0].fail_draw=false;
    checks::check(desktop.draw()!!==1 && delivered==1 && trace.terminals[0].last_height==12 && live.read(app)!!.height==24,"Actual Host success delivers after the old frame, then updates the retained entity");
    clock_ms=132; (void)app.flush()!!;
    checks::check(desktop.draw()!!==1 && delivered==2 && trace.terminals[0].last_height==24,"Next frame renders the first interpolation through retained dependencies");
    clock_ms=148; (void)app.flush()!!;
    checks::check(desktop.draw()!!==1 && delivered==3 && trace.terminals[0].last_height==36 && values[2]==1,"Exact-duration endpoint still requests the source final confirmation frame");
    clock_ms=164; (void)app.flush()!!;
    checks::check(desktop.draw()!!==1 && delivered==4 && trace.terminals[0].last_height==48 && values[3]==1,"Strict completion releases captured entity and stops requesting frames");
    (void)app.flush()!!; (void)desktop.draw()!!;
    checks::check(app.wait_ms()!!==uint::max && !app.needs_work()!! && desktop.draw()!!==0,"Completed real animation pipeline returns to idle without periodic redraw");
    scheduler.set_reduce_motion(true)!!;
    Motion reduced=motion(live,scheduler,clock_ms)!!;
    gpui::FrameHandle last=frame::adopt{Motion}(scheduler,&reduced,&animate)!!;
    clock_ms=180; (void)app.flush()!!; (void)desktop.draw()!!;
    checks::check(delivered==5 && values[4]==1 && last.status()!!.phase==gpui::FramePhase.COMPLETE,"Explicit reduced motion delivers one static endpoint and creates no new demand");
    (void)app.flush()!!; (void)desktop.draw()!!;
    checks::check(app.wait_ms()!!==uint::max,"Reduced-motion endpoint also settles the integrated scheduler");
    first.dispose(); last.dispose(); scheduler.clear()!!;
    desktop.close()!!; live.release()!!; erased.close()!!; store.close()!!; app.close()!!;
    checks::check(trace.opened==trace.closed,"Animation teardown releases fake target and all captured/entity owners");
    io::printn("Animation/frame V202 Host integration passed: retained interpolation, success-only after-presentation delivery, minimized/false/fault retry, strict endpoint, reduced motion and idle teardown; no OS windows");
}
