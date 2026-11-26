// Deterministic retained Host modal-poll driver. Timer delivery is simulated;
// real model, observer, layout, frame and target lifetime paths are exercised.
module window_modal_checks;
import gpui @public,gpui::desktop @public,gpui::entity,gpui::frame,gpui::window_observation,gpui::window_observer_values;
import ui,ui::windows @public,ui::view,ui::views,ui::elements @public,ui::window_frame;
import platform::desktop @public,platform::wake @public,input,desktop_checks @public,std::io,libc;
alias host=module gpui::desktop;alias windows=module ui::windows;alias entity=module gpui::entity;
alias driver=module platform::desktop;alias fake=module desktop_checks;alias Model=fake::Model;
struct Fixture {
    gpui::App app;entity::Store{Model} store;ui::views::Registry erased;
    host::Host desktop;fake::Trace trace;windows::AnyWindowHandle window;
    entity::Entity{Model} live,source;host::RoutedBatch batch;
    uint pulses,presents,frames,observers,updates,window_frames;bool dirty,skip_busy,fail_frame,remove;
}
ulong now_ms;
Fixture* current;
excuse { EXPECTED_FRAME_ERROR }
fn ulong clock()=>now_ms;
fn void check(bool condition,String message){if(!condition){io::eprintfn("MODAL V224 FAILED: %s",message);libc::exit(1);}}
macro bool @fault_is(#expression,fault expected){if(catch error=#expression)return error==expected;return false;}
fn void Fixture.init(&self)
{
    now_ms=100;self.app.init(&clock)!!;self.store.init(&self.app)!!;self.erased.init(&self.app)!!;
    entity::Entity{Model} model=self.store.new({12})!!;self.live=model.clone()!!;self.source=self.store.new({1})!!;
    ui::view::View{Model} root=ui::view::adopt{Model}(&self.app,&model,&fake::render)!!;
    ui::views::AnyView prepared=ui::view::erase{Model}(&self.erased,&root)!!;
    self.trace.host=&self.desktop;driver::Driver ops=fake::ops(&self.trace);ops.poll_repaint=&poll_modal;
    host::init_driver(&self.desktop,&self.app,ops)!!;self.window=self.desktop.open(&prepared,"Modal fake",100,80)!!;
    self.trace.current=self.window;check(self.desktop.draw()!!==1,"Initial ordinary Host frame paints");
    (void)self.app.flush()!!;(void)self.desktop.draw()!!;self.dirty=true;current=self;
}
fn void Fixture.close(&self)
{
    self.app.cancel_subscriptions()!!;if(self.app.frames)self.app.frame_scheduler()!!.clear()!!;
    self.desktop.close()!!;self.live.release()!!;self.source.release()!!;
    self.erased.close()!!;self.store.close()!!;self.app.close()!!;
    check(self.trace.opened==self.trace.closed,"Every target closes once after callback revocation");current=null;
}
fn host::ModalResult? poll_modal(void* user,void* target,input::Batch* output,bool wait,uint timeout,wake::Signal signal,driver::ModalRepaintFn repaint,void* context)
{
    Fixture* f=current;fake::Trace* trace=user;fake::Terminal* terminal=target;
    check(f!=null&&trace==&f.trace,"Borrowed fake callback targets the active Fixture");
    check(@fault_is(f.desktop.close(),host::HOST_BUSY)&&@fault_is(f.desktop.next(&f.batch,false),host::HOST_BUSY),"Public Host reentry stays rejected throughout native poll");
    uint queued=terminal.count;fault callback_error;
    for(uint i=0;i<f.pulses;i++){
        if(f.skip_busy)f.app.active_scopes++;
        driver::ModalPaint? result=repaint(context,{{terminal.width,terminal.height},96,f.dirty});
        if(f.skip_busy)f.app.active_scopes--;
        check(terminal.count==queued&&!terminal.polls,"Timer callback never captures input before outer poll returns");
        if(catch error=result){callback_error=error;break;}
        driver::ModalPaint paint=result;if(paint.presented){f.presents++;f.dirty=false;}
        if(paint.stop)break;
    }
    bool alive=fake::poll(user,target,output,wait,timeout,signal)!;
    // Native poll returns a valid owned batch even when a repaint callback fails.
    return{alive,true,callback_error};
}
fn void? frame(gpui::frame::View{Fixture*} capture,gpui::App* app,gpui::FrameTick tick)
{
    Fixture* f=capture.read()!;f.frames++;
    check(@fault_is(f.desktop.close(),host::HOST_BUSY)&&@fault_is(f.window.remove(),windows::WINDOW_BUSY)&&@fault_is(f.window.render(),windows::WINDOW_BUSY),"Presentation callback cannot close target or publicly reenter render");
    f.window.@update(app;windows::Context context){
        ui::views::AnyView root=context.root_clone()!;root.release()!;
        if(f.remove)context.remove_window()!;context.refresh()!;f.updates++;
    }!;
    if(f.fail_frame)return EXPECTED_FRAME_ERROR~;
    f.live.@update(app;entity::Context{Model} model){model.set({24})!;model.notify()!;}!;
}
fn void? observed(window_observer_values::View{Fixture*} capture,entity::WeakEntity{Model} source,entity::Context{Model} target,windows::Context window)
{
    Fixture* f=capture.read()!;f.observers++;
    check(window.info()!.id.equals(f.window.id),"Original App observer resolves the active retained Window under private permit");
    target.set({source.read(target.app()!)!.height+20})!;window.refresh()!;
    check(@fault_is(f.window.remove(),windows::WINDOW_BUSY),"Observer cannot retire active native callback target");
}
fn void permits()
{
    Fixture* f=mem::new(Fixture);f.init();windows::Record* record=windows::access(f.window)!!;
    record.desktop_busy=true;
    windows::ModalAccess permit=windows::begin_modal_access(f.window)!!;
    check(@fault_is(f.window.render(),windows::WINDOW_BUSY)&&@fault_is(f.window.set_bounds({0,0,5,5}),windows::WINDOW_BUSY)&&@fault_is(f.window.remove(),windows::WINDOW_BUSY),"Scoped authority leaves public render/geometry/retirement guards strict");
    check(@fault_is(windows::begin_context(f.window),windows::WINDOW_BUSY),"Updates are disabled until explicitly scoped gate");
    windows::modal_updates(permit,true)!!;windows::Context context=windows::begin_context(f.window)!!;windows::end_context(context);windows::modal_updates(permit,false)!!;
    f.window.refresh()!!;check(windows::render_modal(permit)!!,"Private matching permit renders actual CPU tree while target remains borrowed");
    windows::end_modal_access(permit);check(@fault_is(windows::render_modal(permit),windows::WINDOW_BUSY),"Saved modal permit expires at scope exit");
    record.modal_serial=ulong::max;check(@fault_is(windows::begin_modal_access(f.window),gpui::GENERATION_EXHAUSTED),"Optimized modal serial exhaustion rejects before authority publication");record.modal_serial=permit.serial;record.desktop_busy=false;
    f.close();mem::free(f);
}
fn void callbacks_and_input()
{
    Fixture* f=mem::new(Fixture);f.init();f.pulses=3;
    gpui::Subscription observer=window_observation::observe_in{Model,Model,Fixture*}(&f.app,f.source,f.live,windows::visual_origin(&f.app,f.window)!!,f,&observed)!!;
    (void)f.app.flush()!!;
    f.source.@update(&f.app;entity::Context{Model} value){value.set({7})!!;value.notify()!!;}!!;
    f.trace.terminals[0].events[0]={.kind=input::Kind.KEY_DOWN,.key=input::Key.F5,.key_ticket={1,1}};f.trace.terminals[0].count=1;
    gpui::FrameHandle request=gpui::frame::schedule{Fixture*}(f.app.frame_scheduler()!!,f,&frame,0)!!;
    check(f.desktop.next(&f.batch,false)!!==host::Step.INPUT&&f.batch.input.count==1&&f.batch.input.storage[0].key_ticket.present(),"Outer poll alone captures original queued key after modal updates");
    if(!(f.observers==1&&f.frames==1&&f.updates==1&&f.presents>=1&&f.trace.terminals[0].last_height==24))io::eprintfn("modal diagnostics observers=%s frames=%s updates=%s presents=%s height=%s",f.observers,f.frames,f.updates,f.presents,f.trace.terminals[0].last_height);
    check(f.observers==1&&f.frames==1&&f.updates==1&&f.presents>=1&&f.trace.terminals[0].last_height==24,"Modal updates run original observer, retained render and post-present frame update");
    check(f.trace.reentrant_rejected&&!windows::access(f.window)!!.modal_active,"Scoped callback authority is revoked before input publication");
    f.desktop.key_decision(f.window,{1,1},true)!!;observer.cancel()!!;request.dispose();f.close();mem::free(f);
}
fn void faults_and_idle()
{
    Fixture* f=mem::new(Fixture);f.init();f.pulses=2;f.trace.terminals[0].skip_draw=true;
    gpui::FrameHandle request=gpui::frame::schedule{Fixture*}(f.app.frame_scheduler()!!,f,&frame,0)!!;
    (void)f.desktop.next(&f.batch,false)!!;check(!f.frames&&!f.presents,"False presentation never delivers ready frame callback");
    f.trace.terminals[0].polls=0;f.trace.terminals[0].skip_draw=false;f.fail_frame=true;
    f.trace.terminals[0].events[0]={.kind=input::Kind.KEY_DOWN,.key=input::Key.F5,.key_ticket={1,2}};f.trace.terminals[0].count=1;
    check(@fault_is(f.desktop.next(&f.batch,false),EXPECTED_FRAME_ERROR)&&f.desktop.state.pending_poll&&f.trace.terminals[0].pending.present(),"Callback fault retains captured batch/ticket before propagating exact fault");
    uint polls=f.trace.terminals[0].polls;check(f.desktop.next(&f.batch,false)!!==host::Step.INPUT&&f.trace.terminals[0].polls==polls&&f.batch.input.storage[0].key_ticket.sequence==2,"Retry publishes held batch without another native poll");
    f.desktop.key_decision(f.window,{1,2},true)!!;request.dispose();f.fail_frame=false;
    (void)f.app.flush()!!;(void)f.desktop.draw()!!;f.trace.terminals[0].polls=0;f.dirty=false;uint draws=f.trace.terminals[0].draws;
    (void)f.desktop.next(&f.batch,false)!!;check(f.trace.terminals[0].draws==draws&&!f.app.needs_work()!!,"Idle timer pulses do not produce perpetual frames");
    f.trace.terminals[0].polls=0;f.skip_busy=true;f.dirty=true;(void)f.desktop.next(&f.batch,false)!!;check(f.trace.terminals[0].draws==draws,"Active App scopes defer modal repaint without clearing guards");
    f.close();mem::free(f);
}
fn void removal()
{
    Fixture* f=mem::new(Fixture);f.init();f.pulses=1;f.remove=true;
    gpui::FrameHandle request=gpui::frame::schedule{Fixture*}(f.app.frame_scheduler()!!,f,&frame,0)!!;
    check(f.desktop.next(&f.batch,false)!!==host::Step.CLOSED&&f.trace.closed==1&&@fault_is(f.window.info(),windows::STALE_WINDOW),"Context removal defers target retirement until borrowed poll scope ends");
    request.dispose();f.close();mem::free(f);
}
fn void? window_frame(ui::window_frame::View{Fixture*} capture,windows::Context window,gpui::FrameTick tick)
{capture.read()!.window_frames++;}
fn void paused_windows()
{
    Fixture* f=mem::new(Fixture);f.init();f.pulses=1;
    ui::view::View{Model} root=ui::view::clone_entity{Model}(&f.app,f.live,&fake::render)!!;
    ui::views::AnyView prepared=ui::view::erase{Model}(&f.erased,&root)!!;
    windows::AnyWindowHandle peer=f.desktop.open(&prepared,"Paused peer",100,80)!!;
    check(f.desktop.draw()!!==1,"Independent peer commits before pausing");
    peer.set_bounds({0,0,0,0})!!;
    windows::access(peer)!!.desktop.needs_present=true;
    windows::NextFrameHandle next=ui::window_frame::schedule{Fixture*}(peer.frame_scheduler()!!,f,&window_frame,0)!!;
    uint peer_draws=f.trace.terminals[1].draws;
    (void)f.desktop.next(&f.batch,false)!!;
    check(f.trace.terminals[1].draws==peer_draws&&next.status()!!.phase==gpui::FramePhase.READY&&!f.window_frames,
        "Modal repaint preserves logical pause despite cached positive native extent and pending presentation");
    peer.set_bounds({0,0,100,80})!!;
    (void)f.desktop.draw()!!;
    check(f.trace.terminals[1].draws==peer_draws+1&&f.window_frames==1&&next.status()!!.phase==gpui::FramePhase.COMPLETE,
        "Explicit resume presents peer and accepts its retained callback once");
    next.dispose();f.close();mem::free(f);
    f=mem::new(Fixture);f.init();f.pulses=2;
    f.window.set_bounds({0,0,0,0})!!;windows::access(f.window)!!.desktop.needs_present=true;
    next=ui::window_frame::schedule{Fixture*}(f.window.frame_scheduler()!!,f,&window_frame,0)!!;
    uint current_draws=f.trace.terminals[0].draws;
    (void)f.desktop.next(&f.batch,false)!!;
    check(f.trace.terminals[0].draws==current_draws&&next.status()!!.phase==gpui::FramePhase.READY&&!f.window_frames,
        "Modal polling target also retains pause and ready callback without presentation");
    check(!f.desktop.draw()!!&&!f.app.needs_work()!!&&f.app.wait_ms()!!==uint::max,
        "Paused ready callbacks and pending scene do not create repeated foreground demand");
    f.window.set_bounds({0,0,100,80})!!;
    check(f.desktop.draw()!!==1&&f.window_frames==1,"Resumed modal target accepts its original callback exactly once");
    next.dispose();f.close();mem::free(f);
    f=mem::new(Fixture);f.init();f.pulses=1;
    f.window.set_bounds({0,0,0,0})!!;
    next=ui::window_frame::schedule{Fixture*}(f.window.frame_scheduler()!!,f,&window_frame,0)!!;
    current_draws=f.trace.terminals[0].draws;f.trace.terminals[0].width=120;
    (void)f.desktop.next(&f.batch,false)!!;
    check(f.window.info()!!.bounds.width==120&&f.trace.terminals[0].draws==current_draws+1&&f.window_frames==1,
        "Real modal extent change resumes paused geometry and accepts callback before presentation");
    next.dispose();f.close();mem::free(f);
}
fn void run(){permits();callbacks_and_input();faults_and_idle();removal();paused_windows();io::printn("V224 modal retained checks passed: permit scopes, original observers, success-only frame delivery, strict reentry, queued input, fault replay, idle, deferred retirement and paused peers");}
