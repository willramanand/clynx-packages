// Headless retained lifecycle/release transport; no native windows or desktop mutation.
module window_lifecycle_checks;
import gpui::app_context @public,gpui @public,gpui::entity @public,gpui::release_observation,gpui::window_release_observation,gpui::released_values,gpui::lifecycle_values,gpui::window_lifecycle_observation;
import gpui::desktop @public,desktop_checks @public,ui::views,ui::view,platform::desktop @public;
import ui,ui::windows @public,ui::elements @public,window_observation_checks @public,ownership,input,std::io,libc;
alias entity=module gpui::entity;alias windows=module ui::windows;alias fakes=module window_observation_checks;
struct Plain {uint number;}
struct Trace {uint calls,drops,clones,owners;uint[256] log;uint count;bool fail,remove;}
struct Payload {Trace* trace;uint tag;}
struct OwnedSource {Trace* trace;uint number;bool live;}
struct OwnedCapture {Trace* trace;bool live;}
alias Capture=lifecycle_values::View{Payload};alias Dying=released_values::View{Plain};
Dying escaped;lifecycle_values::View{OwnedCapture} escaped_owned_capture;bool check_expired;entity::Entity{Plain} chained;gpui::Subscription chained_subscription,current_release;entity::WeakEntity{Plain} weak_source;
excuse { EXPECTED_FAULT }
fn void check(bool condition,String message){if(!condition){io::eprintfn("WINDOW LIFECYCLE V218 FAILED: %s",message);libc::exit(1);}}
macro bool @fault_is(#expression,fault expected){if(catch error=#expression)return error==expected;return false;}
fn void OwnedSource.dispose(&self){if(self.live){self.trace.drops++;self.trace.owners--;*self={};}}
fn OwnedSource? OwnedSource.clone(self){self.trace.clones++;self.trace.owners++;return self;}
fn void OwnedCapture.dispose(&self){if(self.live){self.trace.drops++;self.trace.owners--;*self={};}}
fn OwnedCapture? OwnedCapture.clone(self){self.trace.clones++;self.trace.owners++;return self;}
fn void? released(Capture capture,Dying dying,gpui::App* app)
{
    Payload value=capture.read()!;value.trace.calls++;
    if(check_expired)check(@fault_is(escaped.read(),gpui::STALE_CONTEXT),"Each release callback gets a new expiring dying-value scope");
    Plain original=dying.read()!;value.trace.log[value.trace.count++]=original.number;
    check(dying.identity()!.value_type==Plain,"Dying value carries copied original checked identity");
    if(value.tag==1){original.number+=10;dying.set(original)!;escaped=dying;check_expired=true;}
    if(value.tag==77)
    {
        chained_subscription=release_observation::observe{Plain,Payload}(app,chained,{value.trace,0},&released)!;
        current_release.cancel()!;check(capture.read()!.tag==77,"Self cancellation preserves capture until release callback exits");chained.release()!;
    }
    if(value.trace.fail && value.tag==1)return EXPECTED_FAULT~;
}
fn void release_values_and_scopes()
{
    gpui::App app;app.init()!!;entity::Store{Plain}* store=mem::new(entity::Store{Plain});store.init(&app)!!;
    entity::Entity{Plain} source=store.new({4})!!;weak_source=source.downgrade()!!;Trace trace;check_expired=false;
    gpui::Subscription first=release_observation::observe{Plain,Payload}(&app,source,{&trace,1},&released)!!;
    gpui::Subscription second=release_observation::observe{Plain,Payload}(&app,source,{&trace,2},&released)!!;
    check(first.status()!!.phase==gpui::SubscriptionPhase.ACTIVE && !app.effect_count && app.window_lifecycle.reserved==1,"Release observers activate immediately and share one promised future effect/typed box per subject");
    source.release()!!;check(@fault_is(weak_source.upgrade(),ownership::STALE_HANDLE),"Source identity retires before queued callbacks and cannot resurrect");store.close()!!;mem::free(store);
    check(!trace.calls && app.window_lifecycle.release_count==1 && !app.window_lifecycle.reserved,"Final release retires identity and publishes preserved state without callback/allocation");
    check(app.flush()!!==2 && trace.calls==2 && trace.log[0]==4 && trace.log[1]==14,"App.flush delivers real mutable dying state in registration order after original Store header is freed");
    check(@fault_is(escaped.read(),gpui::STALE_CONTEXT) && first.status()!!.phase==gpui::SubscriptionPhase.CANCELLED && second.status()!!.phase==gpui::SubscriptionPhase.CANCELLED,"One-shot registrations and callback views expire after dispatch");
    first.cancel()!!;second.cancel()!!;app.close()!!;check_expired=false;
}
fn void? owned_released(lifecycle_values::View{Payload} capture,released_values::View{OwnedSource} dying,gpui::App* app)
{
    Payload value=capture.read()!;value.trace.calls++;
    bool mutating=app.global_mutating;app.global_mutating=true;
    bool blocked=@fault_is(dying.take(),gpui::GLOBAL_BUSY);app.global_mutating=mutating;
    check(blocked && dying.has_value()!,"Released state cannot be taken during protected disposal/mutation");
    check(@fault_is(dying.adopt(null),gpui::INVALID_ENTITY_STATE) && dying.has_value()!,"Invalid released-state adoption preserves actual value");
    OwnedSource taken=dying.take()!;check(!dying.has_value()! && @fault_is(dying.take(),gpui::RELEASE_VALUE_EMPTY),"Explicit take transfers dying state only once");dying.adopt(&taken)!;check(!taken.live && dying.has_value()!,"Explicit adoption returns checked ownership to final disposal");
    OwnedSource copied=dying.clone_owned()!;check(copied.live && copied.number==7,"Owned dying state supports explicit clone");copied.dispose();
    if(value.trace.fail)return EXPECTED_FAULT~;
}
fn void owned_release_and_faults()
{
    gpui::App app;app.init()!!;entity::Store{OwnedSource} store;store.init(&app)!!;Trace trace;trace.owners=1;
    OwnedSource initial={&trace,7,true};entity::Entity{OwnedSource} source=store.adopt(&initial)!!;
    gpui::Subscription first=release_observation::observe{OwnedSource,Payload}(&app,source,{&trace,1},&owned_released)!!;
    gpui::Subscription second=release_observation::observe{OwnedSource,Payload}(&app,source,{&trace,2},&owned_released)!!;
    source.release()!!;check(!trace.drops && trace.owners==1,"Actual owned state survives original last owner until release callbacks finish");
    trace.fail=true;check(@fault_is(app.flush(),EXPECTED_FAULT) && trace.calls==2 && trace.clones==2 && trace.drops==3 && !trace.owners && !app.active_scopes && !app.flushing,"Callback faults continue other release listeners and dispose real state and callback clones exactly once");
    first.cancel()!!;second.cancel()!!;
    trace.fail=false;trace.owners=1;initial={&trace,7,true};source=store.adopt(&initial)!!;
    first=release_observation::observe{OwnedSource,Payload}(&app,source,{&trace,0},&owned_released)!!;first.cancel()!!;
    uint drops=trace.drops;source.release()!!;
    check(trace.drops==drops+1 && !app.window_lifecycle.release_count && !app.window_lifecycle.reserved,"No remaining listeners preserve existing immediate state disposal and release all reservations");
    trace.owners=1;initial={&trace,7,true};source=store.adopt(&initial)!!;
    first=release_observation::observe{OwnedSource,Payload}(&app,source,{&trace,0},&owned_released)!!;source.release()!!;uint calls=trace.calls;
    app.discard_releases()!!;check(trace.calls==calls && !trace.owners && !app.effect_count,"Explicit discard drops queued actual state and cancels listeners without callback");
    first.cancel()!!;store.close()!!;app.close()!!;
}
fn void reentrant_and_close()
{
    gpui::App app;app.init()!!;entity::Store{Plain} store;store.init(&app)!!;Trace trace;check_expired=false;
    entity::Entity{Plain} first=store.new({1})!!;chained=store.new({2})!!;
    current_release=release_observation::observe{Plain,Payload}(&app,first,{&trace,77},&released)!!;first.release()!!;
    check(app.flush()!!==1 && trace.calls==1 && app.window_lifecycle.release_count==1,"Release callback can register a different subject and retire it without overwriting in-flight packet");
    check(app.flush()!!==1 && trace.calls==2 && trace.log[1]==2,"Reentrant released subject waits next effect cycle and drops its own state once");
    chained_subscription.cancel()!!;store.close()!!;app.close()!!;
    gpui::App second;second.init()!!;entity::Store{OwnedSource} owned;owned.init(&second)!!;Trace cleanup;cleanup.owners=1;
    OwnedSource value={&cleanup,7,true};entity::Entity{OwnedSource} source=owned.adopt(&value)!!;
    gpui::Subscription token=release_observation::observe{OwnedSource,Payload}(&second,source,{&cleanup,0},&owned_released)!!;
    source.release()!!;owned.close()!!;second.close()!!;
    check(!cleanup.calls && cleanup.drops==1 && !cleanup.owners,"App.close discards queued actual state and captures once without firing callbacks");
}
fn void? abort_creation(gpui::App* app,entity::Store{Plain}* store,Plain* source,Trace* trace)
{
    (void)gpui::app_context::@new{Plain}(app,store,source;entity::Construction{Plain} builder)
    {
        entity::Entity{Plain} owner=builder.entity()!;defer owner.release()!!;
        current_release=release_observation::observe{Plain,Payload}(app,owner,{trace,0},&released)!;
        return EXPECTED_FAULT~;
    }!;
}
fn void creation_abort()
{
    gpui::App app;app.init()!!;entity::Store{Plain} store;store.init(&app)!!;Trace trace;Plain source={12};
    check(@fault_is(abort_creation(&app,&store,&source,&trace),EXPECTED_FAULT) && source.number==12 && !app.window_lifecycle.reserved && !app.window_lifecycle.release_count && !app.reserved_creations,"Failed construction cancels preallocated release box/effect/capture without pretending uninitialized state was released");
    check(!app.flush()!! && !trace.calls,"Aborted uninitialized entity fires no release value callback");current_release.cancel()!!;store.close()!!;app.close()!!;
}
fn void? window_released(Capture capture,Dying dying,windows::Context window)
{Payload value=capture.read()!;value.trace.calls++;value.trace.log[value.trace.count++]=dying.read()!.number;}
fn void? target_released(Capture capture,Dying dying,entity::Context{fakes::TargetState} target,windows::Context window)
{Payload value=capture.read()!;value.trace.calls++;fakes::TargetState state=target.read()!;state.last=dying.read()!.number;state.window=window.info()!.id;target.set(state)!;}
fn void fixed_release_routes()
{
    fakes::Fixture* f=mem::new(fakes::Fixture);f.init();entity::Store{Plain} store;store.init(&f.app)!!;entity::Entity{Plain} source=store.new({8})!!;Trace trace;
    gpui::Subscription first=release_observation::observe_in{Plain,Payload}(&f.app,source,f.origin,{&trace,1},&window_released)!!;
    gpui::Subscription second=window_release_observation::observe_release_in{Plain,fakes::TargetState,Payload}(&f.app,source,f.target,f.origin,{&trace,2},&target_released)!!;
    (void)f.b.render()!!;source.release()!!;
    check(f.app.flush()!!==2 && trace.calls==2 && f.target.read(&f.app)!!.window.equals(f.a.id),"Both App and target release_in callbacks retain fixed registration Window rather than latest target render");
    source=store.new({9})!!;first=release_observation::observe_in{Plain,Payload}(&f.app,source,f.origin,{&trace,3},&window_released)!!;f.a.remove()!!;source.release()!!;
    uint calls=trace.calls;check(f.app.flush()!!==1 && trace.calls==calls && first.status()!!.phase==gpui::SubscriptionPhase.CANCELLED,"Closed fixed Window skips one-shot release callback and consumes capture/state");
    first.cancel()!!;second.cancel()!!;store.close()!!;f.close();mem::free(f);
}
fn void? changed(Capture capture,windows::LifecycleChange change,entity::Context{fakes::TargetState} target,windows::Context window)
{
    Payload value=capture.read()!;value.trace.calls++;value.trace.log[value.trace.count++]=(uint)change.kind+1;
    fakes::TargetState state=target.read()!;state.last=(uint)change.state.bounds.width;state.window=window.info()!.id;target.set(state)!;
    if(value.tag==99){value.tag=0;capture.set(value)!;ui::Rect bounds=window.info()!.bounds;bounds.width++;window.set_bounds(bounds)!;}
    if(value.trace.remove)window.remove_window()!;
    if(value.trace.fail)return EXPECTED_FAULT~;
}
fn void window_notices()
{
    fakes::Fixture* f=mem::new(fakes::Fixture);f.init();Trace trace;
    gpui::Subscription bounds=window_lifecycle_observation::observe_bounds{fakes::TargetState,Payload}(&f.app,f.target,f.origin,{&trace,0},&changed)!!;
    gpui::Subscription active=window_lifecycle_observation::observe_activation{fakes::TargetState,Payload}(&f.app,f.target,f.origin,{&trace,0},&changed)!!;
    check(bounds.status()!!.phase==gpui::SubscriptionPhase.ACTIVE && !f.app.effect_count,"Bounds/activation observers register immediately");
    f.a.set_bounds({1,2,90,55})!!;check(!trace.calls && f.a.info()!!.bounds.width==90,"Retained geometry publishes before copied notice delivery");
    gpui::Subscription late=window_lifecycle_observation::observe_bounds{fakes::TargetState,Payload}(&f.app,f.target,f.origin,{&trace,0},&changed)!!;
    check(f.app.flush()!!==1 && trace.calls==1 && f.target.read(&f.app)!!.last==90,"A late immediate observer cannot receive past queued bounds notice");late.cancel()!!;
    f.a.activation_changed(false)!!;
    check(!f.a.is_active()!! && f.app.flush()!!==2 && trace.log[1]==2 && trace.log[2]==1,"Activation queues source activation-then-bounds order with copied active state");
    f.a.bounds_changed()!!;check(f.app.flush()!!==1,"Explicit bounds_changed notifies even at equal retained bounds");
    gpui::Subscription reentry=window_lifecycle_observation::observe_bounds{fakes::TargetState,Payload}(&f.app,f.target,f.origin,{&trace,99},&changed)!!;
    f.a.bounds_changed()!!;check(f.app.flush()!!==2 && f.app.window_lifecycle.notice_count==1 && f.a.info()!!.bounds.width==91,"Callback-triggered bounds mutation publishes state and queues future notice instead of recursive delivery");
    check(f.app.flush()!!==2,"Reentrant copied notice waits next effect cycle");reentry.cancel()!!;
    trace.fail=true;f.a.activation_changed(true)!!;check(@fault_is(f.app.flush(),EXPECTED_FAULT) && !f.app.active_scopes && !f.app.current_windows.depth,"Lifecycle callback faults continue ordered remaining notice and clean scoped contexts");trace.fail=false;
    uint calls=trace.calls;f.a.set_bounds({0,0,91,56})!!;f.a.remove()!!;
    check(bounds.status()!!.phase==gpui::SubscriptionPhase.CANCELLED && active.status()!!.phase==gpui::SubscriptionPhase.CANCELLED && !f.app.flush()!! && trace.calls==calls,"Window retirement cancels owned bounds/activation registrations before queued delivery");
    bounds.cancel()!!;active.cancel()!!;f.close();mem::free(f);
}
fn void? owned_window(lifecycle_values::View{OwnedCapture} capture,Dying dying,windows::Context window)
{escaped_owned_capture=capture;OwnedCapture copy=capture.clone_owned()!;defer copy.dispose();copy.trace.calls++;(void)dying.read()!;}
fn void? owned_target(lifecycle_values::View{OwnedCapture} capture,Dying dying,entity::Context{fakes::TargetState} target,windows::Context window)
{owned_window(capture,dying,window)!;}
fn void? owned_notice(lifecycle_values::View{OwnedCapture} capture,windows::LifecycleChange change,entity::Context{fakes::TargetState} target,windows::Context window)
{escaped_owned_capture=capture;OwnedCapture copy=capture.clone_owned()!;defer copy.dispose();copy.trace.calls++;}
fn void owned_lifecycle_captures()
{
    fakes::Fixture* f=mem::new(fakes::Fixture);f.init();entity::Store{Plain} store;store.init(&f.app)!!;Trace trace;trace.owners=1;OwnedCapture payload={&trace,true};
    entity::Entity{Plain} source=store.new({3})!!;
    gpui::Subscription token=release_observation::adopt_in{Plain,OwnedCapture}(&f.app,source,f.origin,&payload,&owned_window)!!;
    check(!payload.live,"Owned App release_in capture adopts explicitly");source.release()!!;check(f.app.flush()!!==1 && trace.calls==1 && trace.drops==2 && !trace.owners,"Owned fixed release capture and its callback clone each dispose once");
    check(@fault_is(escaped_owned_capture.clone_owned(),gpui::STALE_CONTEXT),"Owned lifecycle capture view expires after callback");
    trace.owners=1;payload={&trace,true};source=store.new({4})!!;
    token=window_release_observation::clone_in{Plain,fakes::TargetState,OwnedCapture}(&f.app,source,f.target,f.origin,payload,&owned_target)!!;payload.dispose();source.release()!!;
    check(f.app.flush()!!==1 && !trace.owners && trace.calls==2,"Target release callback capture clone retains no target/window owner and cleans on one-shot delivery");
    trace.owners=1;payload={&trace,true};
    token=window_lifecycle_observation::clone_bounds{fakes::TargetState,OwnedCapture}(&f.app,f.target,f.origin,payload,&owned_notice)!!;payload.dispose();f.a.bounds_changed()!!;
    check(f.app.flush()!!==1 && trace.owners==1,"Bounds callback capture remains owned by live registration after explicit callback clone");f.a.remove()!!;
    check(!trace.owners && token.status()!!.phase==gpui::SubscriptionPhase.CANCELLED,"Window retirement disposes owned lifecycle capture");
    trace.owners=1;payload={&trace,true};
    check(@fault_is(window_lifecycle_observation::adopt_activation{fakes::TargetState,OwnedCapture}(&f.app,f.target,f.origin,&payload,&owned_notice),windows::STALE_WINDOW) && payload.live && trace.owners==1,"Closed Window admission preserves caller's owned capture");
    windows::VisualOrigin origin=windows::visual_origin(&f.app,f.b)!!;
    token=window_lifecycle_observation::adopt_activation{fakes::TargetState,OwnedCapture}(&f.app,f.target,origin,&payload,&owned_notice)!!;f.b.activation_changed(false)!!;
    check(f.app.flush()!!==1 && trace.owners==1,"Activation callback supports owned capture cloning without implicit retain");token.dispose();check(!trace.owners,"Explicit cancellation releases final owned capture");
    store.close()!!;f.close();mem::free(f);
}
fn void reserved_effect_and_cancel()
{
    fakes::Fixture* f=mem::new(fakes::Fixture);f.init();entity::Store{Plain} store;store.init(&f.app)!!;entity::Entity{Plain} source=store.new({5})!!;weak_source=source.downgrade()!!;Trace trace;check_expired=false;
    gpui::Subscription release=release_observation::observe{Plain,Payload}(&f.app,source,{&trace,0},&released)!!;
    for(uint i=0;i<gpui::EFFECT_LIMIT-1;i++)
    {gpui::Subscription token=gpui::observation::observe{fakes::SourceState,fakes::TargetState}(&f.app,f.source,f.target,&fakes::ignored_source)!!;token.cancel()!!;}
    check(@fault_is(gpui::observation::observe{fakes::SourceState,fakes::TargetState}(&f.app,f.source,f.target,&fakes::ignored_source),gpui::CAPACITY) && f.app.window_lifecycle.reserved==1,"Ordinary effect admission preserves promised future release capacity");
    source.release()!!;check(f.app.effect_count==gpui::EFFECT_LIMIT && f.app.window_lifecycle.release_count==1,"Last owner consumes exactly its promised release slot even when ordinary effect queue is full");
    check(f.app.flush()!!==1 && trace.calls==1 && !f.app.window_lifecycle.release_count,"Cancelled activation pressure does not block release callback delivery");release.cancel()!!;
    source=store.new({6})!!;Trace captured;captured.owners=1;OwnedCapture payload={&captured,true};
    gpui::Subscription? target=window_release_observation::adopt_in{Plain,fakes::TargetState,OwnedCapture}(&f.app,source,f.target,f.origin,&payload,null);
    check(@fault_is(target,gpui::INVALID_CALLBACK) && payload.live && captured.owners==1,"Invalid callback rejects before capture ownership/reservation publication");payload.dispose();
    source.release()!!;store.close()!!;f.close();mem::free(f);
}
fn void fake_close(void* user,void* native)
{desktop_checks::Terminal* terminal=native;terminal.pending={};desktop_checks::close(user,native);}
fn void host_replay()
{
    gpui::App app;app.init()!!;entity::Store{desktop_checks::Model} models;models.init(&app)!!;
    entity::Store{fakes::TargetState} targets;targets.init(&app)!!;entity::Entity{fakes::TargetState} target=targets.new((fakes::TargetState){})!!;
    ui::views::Registry erased;erased.init(&app)!!;
    entity::Entity{desktop_checks::Model} model=models.new({12})!!;
    ui::view::View{desktop_checks::Model} view=ui::view::adopt{desktop_checks::Model}(&app,&model,&desktop_checks::render)!!;
    ui::views::AnyView prepared=ui::view::erase{desktop_checks::Model}(&erased,&view)!!;
    gpui::desktop::Host host;desktop_checks::Trace* driver=mem::new(desktop_checks::Trace);driver.host=&host;
    platform::desktop::Driver ops=desktop_checks::ops(driver);ops.close=&fake_close;
    gpui::desktop::init_driver(&host,&app,ops)!!;windows::AnyWindowHandle window=host.open(&prepared,"Lifecycle replay",100,80)!!;
    windows::VisualOrigin origin=windows::visual_origin(&app,window)!!;Trace trace;
    gpui::Subscription watcher=window_lifecycle_observation::observe_bounds{fakes::TargetState,Payload}(&app,target,origin,{&trace,0},&changed)!!;
    gpui::desktop::RoutedBatch* batch=mem::new(gpui::desktop::RoutedBatch);defer mem::free(batch);
    for(uint round=0;round<3;round++)
    {
        for(uint i=0;i<gpui::LIFECYCLE_LIMIT;i++)window.bounds_changed()!!;
        check(app.window_lifecycle.notice_count==gpui::LIFECYCLE_LIMIT,"Copied notice queue is bounded before polling test");
        driver.terminals[0].width=120+round;driver.terminals[0].dirty=true;
        driver.terminals[0].events[0]={.kind=input::Kind.KEY_DOWN,.key=input::Key.F5,.key_ticket={1,(ulong)round+1}};driver.terminals[0].count=1;
        uint polls=driver.terminals[0].polls;batch.window={};
        check(@fault_is(host.next(batch,false),gpui::CAPACITY) && host.state.pending_poll && driver.terminals[0].polls==polls+1 && !windows::access(window)!!.desktop.pending.present() && window.info()!!.bounds.width!=120+(float)round && !batch.window.registry,"Bounds admission fault retains one scratch batch without publishing ticket/output/geometry");
        check(@fault_is(host.next(batch,false),gpui::CAPACITY) && driver.terminals[0].polls==polls+1,"Retry under pressure never polls native driver again with hidden pending key");
        if(round==0)
        {
            check(app.flush()!!==gpui::LIFECYCLE_LIMIT,"Old copied notices drain normally");
            check(host.next(batch,false)!!==gpui::desktop::Step.INPUT && driver.terminals[0].polls==polls+1 && batch.input.storage[0].key_ticket.sequence==1 && window.info()!!.bounds.width==120 && !host.state.pending_poll,"After drain the exact retained batch/ticket publishes once without a second poll");
            host.key_decision(window,{1,1},true)!!;check(!driver.terminals[0].pending.present(),"Recovered native key ticket reaches normal explicit decision");(void)app.flush()!!;
            model=models.new({14})!!;view=ui::view::adopt{desktop_checks::Model}(&app,&model,&desktop_checks::render)!!;prepared=ui::view::erase{desktop_checks::Model}(&erased,&view)!!;
            windows::AnyWindowHandle peer=host.open(&prepared,"Replay fairness",100,80)!!;
            driver.terminals[0].fail_poll=true;
            check(host.next(batch,false)!!==gpui::desktop::Step.INPUT && batch.window.id.equals(peer.id),"Successful replay advances round-robin routing before revisiting prior driver");
            driver.terminals[0].fail_poll=false;peer.remove()!!;

        }
        else if(round==1)
        {
            window.remove()!!;
            check(host.next(batch,false)!!==gpui::desktop::Step.CLOSED && !host.state.pending_poll && !driver.terminals[0].pending.present(),"Closed target clears retained poll/ticket using close cleanup without another driver poll");
            (void)app.flush()!!;break;
        }
    }
    watcher.cancel()!!;
    model=models.new({13})!!;view=ui::view::adopt{desktop_checks::Model}(&app,&model,&desktop_checks::render)!!;prepared=ui::view::erase{desktop_checks::Model}(&erased,&view)!!;
    window=host.open(&prepared,"Lifecycle close replay",100,80)!!;origin=windows::visual_origin(&app,window)!!;
    watcher=window_lifecycle_observation::observe_bounds{fakes::TargetState,Payload}(&app,target,origin,{&trace,0},&changed)!!;
    for(uint i=0;i<gpui::LIFECYCLE_LIMIT;i++)window.bounds_changed()!!;
    driver.terminals[2].width=140;driver.terminals[2].events[0]={.kind=input::Kind.KEY_DOWN,.key=input::Key.F5,.key_ticket={2,1}};driver.terminals[2].count=1;
    check(@fault_is(host.next(batch,false),gpui::CAPACITY) && host.state.pending_poll && driver.terminals[2].pending.present(),"Second retained native batch exercises Host-close cleanup under queue pressure");
    host.close()!!;check(!driver.terminals[2].pending.present() && @fault_is(host.next(batch,false),gpui::desktop::HOST_CLOSED),"Host.close closes actual pending native target and makes retained replay inaccessible");watcher.cancel()!!;
    erased.close()!!;target.release()!!;targets.close()!!;models.close()!!;app.close()!!;check(driver.opened==driver.closed,"Fake native target closes exactly once through replay retirement");mem::free(driver);
}
fn void close_preflight_guards()
{
    gpui::App app;app.init()!!;(void)app.frame_scheduler()!!;
    gpui::FrameState* frames=app.frames;gpui::WindowLifecycleState* life=gpui::lifecycle_state(&app);life.notice_count=1;
    check(@fault_is(gpui::close_preflight(&app),gpui::INVALID_EFFECT) && @fault_is(app.close(),gpui::INVALID_EFFECT) && !app.closed && app.frames==frames && app.window_lifecycle==life,"Read-only close preflight checks malformed lifecycle/effect state before releasing any owned internal scheduler");
    life.notice_count=0;app.close()!!;
}
fn void run(){close_preflight_guards();release_values_and_scopes();owned_release_and_faults();reentrant_and_close();creation_abort();fixed_release_routes();window_notices();owned_lifecycle_captures();reserved_effect_and_cancel();host_replay();io::printn("V218 release/bounds/activation headless checks passed");}
