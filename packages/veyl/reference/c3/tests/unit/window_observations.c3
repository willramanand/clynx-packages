// Headless CPU Window/observer transport; never creates a native window.
module window_observation_checks;
import gpui @public,gpui::entity @public,gpui::emission,gpui::globals,gpui::event_values;
import gpui::window_observation,gpui::window_subscription,gpui::window_global_observation,gpui::window_observer_values;
import gpui::observation,gpui::event_subscription,gpui::global_observation;
import ui,ui::view,ui::views @public,ui::windows @public,ui::elements @public,ownership,std::io,libc;
alias entity=module gpui::entity;alias windows=module ui::windows;alias views=module ui::views;alias el=module ui::elements;alias view=module ui::view;
struct SourceState {uint value;}
struct TargetState {uint notifications,events,globals,last,marker;windows::WindowId window;}
struct Event {uint value;}
struct Global {uint value;}
struct Root {entity::WeakEntity{TargetState} target;}
struct Trace {uint calls,drops,clones,owners;bool fail,cancel,remove,spawn;}
struct Payload {Trace* trace;uint marker;}
struct Owned {Trace* trace;uint marker;bool live;}
alias Source=entity::Entity{SourceState};alias Target=entity::Entity{TargetState};alias WeakSource=entity::WeakEntity{SourceState};alias Context=entity::Context{TargetState};
alias Capture=window_observer_values::View{Payload};alias OwnedCapture=window_observer_values::View{Owned};
excuse { CALLBACK_FAILED,CLONE_FAILED }
Capture escaped;OwnedCapture escaped_owned;gpui::Subscription current;gpui::Subscription[2] spawned;bool fail_clone;
fn void check(bool value,String message){if(!value){io::eprintfn("WINDOW OBSERVATIONS V216 FAILED: %s",message);libc::exit(1);}}
macro bool @fault_is(#expression,fault expected){if(catch error=#expression)return error==expected;return false;}
fn void Owned.dispose(&self){if(self.live){self.trace.drops++;self.trace.owners--;*self={};}}
fn Owned? Owned.clone(self){if(fail_clone)return CLONE_FAILED~;self.trace.clones++;self.trace.owners++;return self;}
fn void? render_root(entity::Context{Root} model,el::ComposeContext builder)
{
    Root value=model.read()!;(void)value.target.read(builder.app()!)!;
    (void)builder.add(el::box((el::Key)4,8).width(el::px(10)).bg(ui::rgb(0xff0000)))!;
}
struct Fixture
{
    gpui::App app;entity::Store{SourceState} sources;entity::Store{TargetState} targets;entity::Store{Root} roots;
    Source source;Target target;views::Registry erased;windows::Registry windows;
    windows::AnyWindowHandle a,b;windows::VisualOrigin origin;
}
fn void Fixture.init(&self)
{
    self.app.init()!!;self.sources.init(&self.app)!!;self.targets.init(&self.app)!!;self.roots.init(&self.app)!!;
    self.source=self.sources.new((SourceState){})!!;self.target=self.targets.new((TargetState){})!!;
    self.erased.init(&self.app)!!;self.windows.init(&self.app)!!;
    for(uint i=0;i<2;i++)
    {
        entity::Entity{Root} root=self.roots.new({self.target.downgrade()!!})!!;
        view::View{Root} typed=view::adopt{Root}(&self.app,&root,&render_root)!!;
        views::AnyView erased=view::erase{Root}(&self.erased,&typed)!!;
        windows::AnyWindowHandle handle=self.windows.create(&erased,{(float)i*100,0,80,50})!!;
        if(i){self.b=handle;}else{self.a=handle;}
    }
    self.origin=windows::visual_origin(&self.app,self.a)!!;
}
fn windows::AnyWindowHandle Fixture.new_window(&self,windows::Registry* registry=null)
{
    if(!registry)registry=&self.windows;
    entity::Entity{Root} root=self.roots.new({self.target.downgrade()!!})!!;
    view::View{Root} typed=view::adopt{Root}(&self.app,&root,&render_root)!!;
    views::AnyView erased=view::erase{Root}(&self.erased,&typed)!!;
    return registry.create(&erased,{0,0,80,50})!!;
}
fn void Fixture.close(&self)
{
    self.app.cancel_subscriptions()!!;self.windows.remove_all()!!;self.windows.close()!!;self.erased.close()!!;
    if(self.source.store)self.source.release()!!;if(self.target.store)self.target.release()!!;
    self.roots.close()!!;self.targets.close()!!;self.sources.close()!!;self.app.close()!!;
}
fn void notify(Fixture* f,uint value=1){f.source.@update(&f.app;entity::Context{SourceState} model){model.set({value})!!;}!!;}
fn void emit(Fixture* f,uint value){f.source.@update(&f.app;entity::Context{SourceState} model){emission::emit{SourceState,Event}(model,{value})!!;}!!;}
fn void? changed(Capture capture,WeakSource source,Context target,windows::Context window)
{
    Payload payload=capture.read()!;payload.trace.calls++;escaped=capture;
    TargetState state=target.read()!;state.notifications++;state.last=source.read(target.app()!)!.value;state.marker=payload.marker;state.window=window.info()!.id;target.set(state)!;
    payload.marker++;capture.set(payload)!;
    if(payload.trace.spawn)
    {
        payload.trace.spawn=false;
        Source live=source.upgrade()!;defer live.release()!!;
        Target owner=target.entity()!;defer owner.release()!!;
        for(uint i=0;i<2;i++)spawned[i]=window_observation::observe_in{SourceState,TargetState,Payload}(target.app()!,live,owner,window.visual_origin()!,{payload.trace,200+i},&changed)!;
    }
    check(@fault_is(target.app()!.flush(),gpui::BORROW_CONFLICT) || @fault_is(target.app()!.flush(),gpui::REENTRANT_FLUSH),"Window callback keeps checked model/window scopes active");
    if(payload.trace.cancel)current.cancel()!;
    if(payload.trace.remove)window.remove_window()!;
    if(payload.trace.fail)return CALLBACK_FAILED~;
}
fn void? event(Capture capture,WeakSource source,event_values::View{Event} emitted,Context target,windows::Context window)
{
    Payload payload=capture.read()!;payload.trace.calls++;
    TargetState state=target.read()!;state.events++;state.last=emitted.read()!.value;state.window=window.info()!.id;target.set(state)!;
}
fn void? global(Capture capture,Context target,windows::Context window)
{
    Payload payload=capture.read()!;payload.trace.calls++;
    TargetState state=target.read()!;state.globals++;state.last=globals::get{Global}(target.app()!)!.value;state.window=window.info()!.id;target.set(state)!;
}
fn void routes_and_activation()
{
    Fixture* f=mem::new(Fixture);f.init();Trace trace;
    notify(f,1);
    current=window_observation::observe_in{SourceState,TargetState,Payload}(&f.app,f.source,f.target,f.origin,{&trace,7},&changed)!!;
    check(current.status()!!.phase==gpui::SubscriptionPhase.PENDING && f.app.flush()!!==0 && !trace.calls,"Queued earlier notification cannot reach pending registration; activation adds no callback count");
    check(current.status()!!.phase==gpui::SubscriptionPhase.ACTIVE,"Ordered internal activation publishes active registration");
    notify(f,2);check(f.app.flush()!!==1 && f.target.read(&f.app)!!.window.equals(f.a.id) && f.target.read(&f.app)!!.marker==7,"Initial observe_in association routes to registration Window");
    check(@fault_is(escaped.read(),gpui::STALE_CONTEXT),"Copied capture view expires at callback scope exit");
    (void)f.b.render()!!;
    notify(f,3);check(f.app.flush()!!==1 && f.target.read(&f.app)!!.window.equals(f.b.id) && f.target.read(&f.app)!!.marker==8,"Entity notification follows latest rendered target Window and mutable copied capture");
    emit(f,10);
    gpui::Subscription events=window_subscription::subscribe_in{SourceState,Event,TargetState,Payload}(&f.app,f.source,f.target,f.origin,{&trace,0},&event)!!;
    check(f.app.flush()!!==0 && !f.target.read(&f.app)!!.events,"Earlier emitted event is excluded before activation");
    emit(f,11);check(f.app.flush()!!==1 && f.target.read(&f.app)!!.last==11 && f.target.read(&f.app)!!.window.equals(f.b.id),"subscribe_in uses dynamic latest route rather than its initial Window");
    gpui::Subscription globals=window_global_observation::observe_global_in{Global,TargetState,Payload}(&f.app,f.target,f.origin,{&trace,0},&global)!!;
    globals::set{Global}(&f.app,{12})!!;
    check(f.app.flush()!!==1 && f.target.read(&f.app)!!.window.equals(f.a.id),"Global observer keeps its fixed registration Window despite later target render");
    f.a.remove()!!;globals::set{Global}(&f.app,{13})!!;uint calls=trace.calls;
    check(f.app.flush()!!==1 && trace.calls==calls && globals.status()!!.phase==gpui::SubscriptionPhase.ACTIVE,"Closed fixed Window skips delivery and retains registration");
    f.b.remove()!!;notify(f,4);calls=trace.calls;
    check(f.app.flush()!!==1 && trace.calls==calls && current.status()!!.phase==gpui::SubscriptionPhase.ACTIVE,"Missing current Window skips notification and retains observer");
    windows::AnyWindowHandle restored=f.new_window();(void)restored.render()!!;notify(f,5);
    check(f.app.flush()!!==1 && f.target.read(&f.app)!!.window.equals(restored.id),"A later real render restores dynamic routing after original Window retirement");
    windows::Record* unavailable=windows::access(restored)!!;unavailable.desktop_busy=true;
    notify(f,6);calls=trace.calls;check(f.app.flush()!!==1 && trace.calls==calls && current.status()!!.phase==gpui::SubscriptionPhase.ACTIVE,"Temporarily unavailable Window skips current notification without deleting observer");unavailable.desktop_busy=false;
    current.cancel()!!;events.cancel()!!;globals.cancel()!!;f.close();mem::free(f);
}
fn void? owned_changed(OwnedCapture capture,WeakSource source,Context target,windows::Context window)
{
    escaped_owned=capture;Owned owned=capture.clone_owned()!;defer owned.dispose();owned.trace.calls++;
    window_observer_values::View{Payload} wrong={capture.token,capture.scope};
    check(@fault_is(wrong.read(),gpui::STALE_CONTEXT),"Capture type authority rejects before typed payload cast");
    if(owned.trace.cancel){current.cancel()!;Owned extra=capture.clone_owned()!;check(extra.live,"Running cancellation keeps owned capture alive through callback");extra.dispose();}
    if(owned.trace.remove)window.remove_window()!;
    if(owned.trace.fail)return CALLBACK_FAILED~;
}
fn void ownership_and_faults()
{
    Fixture* f=mem::new(Fixture);f.init();Trace trace;
    Owned source={&trace,77,true};trace.owners=1;
    current=window_observation::adopt_in{SourceState,TargetState,Owned}(&f.app,f.source,f.target,f.origin,&source,&owned_changed)!!;
    check(!source.live && trace.owners==1,"Owned capture transfers only after complete observer/route admission");
    notify(f);check(f.app.flush()!!==1 && trace.calls==1 && trace.clones==1 && trace.owners==1,"Callback clone_owned owns an independent capture lease");
    check(@fault_is(escaped_owned.clone_owned(),gpui::STALE_CONTEXT),"Owned capture scope expires without retaining callback data");
    current.cancel()!!;check(trace.drops==2 && !trace.owners,"Cancellation drops the registered owned value once after its callback clone");
    source={&trace,88,true};trace.owners++;
    gpui::Subscription cloned=window_observation::clone_in{SourceState,TargetState,Owned}(&f.app,f.source,f.target,f.origin,source,&owned_changed)!!;
    check(source.live && trace.owners==2,"clone_in preserves source and creates an independent registration capture");
    cloned.cancel()!!;source.dispose();check(!trace.owners,"Caller source and registration clone dispose independently");
    Trace bad,good;bad.fail=true;
    current=window_observation::observe_in{SourceState,TargetState,Payload}(&f.app,f.source,f.target,f.origin,{&bad,1},&changed)!!;
    gpui::Subscription other=window_observation::observe_in{SourceState,TargetState,Payload}(&f.app,f.source,f.target,f.origin,{&good,2},&changed)!!;
    notify(f,9);
    check(@fault_is(f.app.flush(),CALLBACK_FAILED) && bad.calls==1 && good.calls==1 && !f.app.active_scopes && !f.app.current_windows.depth && !f.app.flushing,"Callback fault cleans all current-window/model scopes and does not wedge remaining registrations");
    bad.fail=false;bad.cancel=true;notify(f,10);check(f.app.flush()!!==2 && !current.app && good.calls==2,"Self cancellation ends future delivery and preserves rest of batch");
    other.cancel()!!;
    Trace removal;removal.remove=true;
    current=window_observation::observe_in{SourceState,TargetState,Payload}(&f.app,f.source,f.target,f.origin,{&removal,3},&changed)!!;
    notify(f,11);check(f.app.flush()!!==1 && @fault_is(f.a.info(),windows::STALE_WINDOW) && !f.app.current_windows.depth,"Callback Window removal commits after scoped model/route cleanup");current.cancel()!!;
    f.close();mem::free(f);
}
fn void generation_and_reentry()
{
    Fixture* f=mem::new(Fixture);f.init();Trace trace;trace.spawn=true;
    current=window_observation::observe_in{SourceState,TargetState,Payload}(&f.app,f.source,f.target,f.origin,{&trace,100},&changed)!!;
    notify(f);
    gpui::Subscription late=window_observation::observe_in{SourceState,TargetState,Payload}(&f.app,f.source,f.target,f.origin,{&trace,101},&changed)!!;
    check(f.app.flush()!!==1 && trace.calls==1 && late.status()!!.phase==gpui::SubscriptionPhase.ACTIVE && spawned[0].status()!!.phase==gpui::SubscriptionPhase.PENDING && spawned[1].status()!!.phase==gpui::SubscriptionPhase.PENDING,"Reentrant admissions cannot overwrite in-flight activation batch or join the triggering notification");
    check(f.app.flush()!!==0 && spawned[0].status()!!.phase==gpui::SubscriptionPhase.ACTIVE && spawned[1].status()!!.phase==gpui::SubscriptionPhase.ACTIVE,"Callback-created pending registrations activate at next effect cycle without callback count inflation");
    notify(f,2);check(f.app.flush()!!==4 && trace.calls==5,"All active source observers deliver in stable registration order");
    f.app.cancel_subscriptions()!!;
    gpui::Subscription first=window_observation::observe_in{SourceState,TargetState,Payload}(&f.app,f.source,f.target,f.origin,{&trace,1},&changed)!!;
    gpui::Subscription stale=first;first.cancel()!!;
    gpui::Subscription replacement=window_observation::observe_in{SourceState,TargetState,Payload}(&f.app,f.source,f.target,f.origin,{&trace,2},&changed)!!;
    check(!f.app.flush()!! && replacement.status()!!.phase==gpui::SubscriptionPhase.ACTIVE && @fault_is(stale.status(),gpui::STALE_SUBSCRIPTION),"Cancelled pending token cannot revive after slot/generation reuse");
    stale.cancel()!!;notify(f,3);check(f.app.flush()!!==1,"Stale cancellation cannot cancel a reused registration");
    gpui::Subscription alias_copy=replacement;gpui::Subscription taken=replacement.take();check(!replacement.app && alias_copy.status()!!.phase==gpui::SubscriptionPhase.ACTIVE,"take clears source but ordinary assignment aliases registration");taken.cancel()!!;
    check(alias_copy.status()!!.phase==gpui::SubscriptionPhase.CANCELLED,"Alias observes explicit registration cancellation");
    f.close();mem::free(f);
}
fn void? ignored_source(WeakSource source,Context context) { }
fn void? owned_event(OwnedCapture capture,WeakSource source,event_values::View{Event} emitted,Context target,windows::Context window)
{(void)emitted.read()!;owned_changed(capture,source,target,window)!;}
fn void? owned_global(OwnedCapture capture,Context target,windows::Context window)
{owned_changed(capture,{},target,window)!;}
fn void owned_event_global_and_dead_registry()
{
    Fixture* f=mem::new(Fixture);f.init();Trace trace;Owned payload={&trace,1,true};trace.owners=1;
    gpui::Subscription events=window_subscription::adopt_in{SourceState,Event,TargetState,Owned}(&f.app,f.source,f.target,f.origin,&payload,&owned_event)!!;
    check(!payload.live,"Owned event registration adopts capture explicitly");
    Owned original={&trace,2,true};trace.owners++;
    gpui::Subscription global_token=window_global_observation::clone_in{Global,TargetState,Owned}(&f.app,f.target,f.origin,original,&owned_global)!!;
    emit(f,7);globals::set{Global}(&f.app,{1})!!;
    check(f.app.flush()!!==2 && trace.calls==2 && trace.owners==3,"Owned event/global callbacks use scoped clone operations and shared ordered activation");
    events.dispose();global_token.dispose();original.dispose();check(!trace.owners,"All typed event/global capture owners dispose exactly once");
    windows::Registry* temporary=mem::new(windows::Registry);temporary.init(&f.app)!!;
    windows::AnyWindowHandle handle=f.new_window(temporary);
    windows::VisualOrigin origin=windows::visual_origin(&f.app,handle)!!;
    Trace fixed;
    gpui::Subscription retained=window_global_observation::observe_global_in{Global,TargetState,Payload}(&f.app,f.target,origin,{&fixed,1},&global)!!;
    (void)f.app.flush()!!;handle.remove()!!;temporary.close()!!;mem::free(temporary);
    temporary=mem::new(windows::Registry);temporary.init(&f.app)!!;handle=f.new_window(temporary);
    globals::set{Global}(&f.app,{2})!!;
    check(f.app.flush()!!==1 && !fixed.calls && retained.status()!!.phase==gpui::SubscriptionPhase.ACTIVE,"Fixed binding resolves live App registration before touching a freed/reused Window Registry header");
    retained.detach()!!;check(!retained.app,"detach explicitly leaves registration owned by App");f.app.cancel_subscriptions()!!;
    handle.remove()!!;temporary.close()!!;mem::free(temporary);f.close();mem::free(f);
}
fn void admission_and_retirement()
{
    Fixture* f=mem::new(Fixture);f.init();Trace trace;Owned source={&trace,1,true};trace.owners=1;
    for(uint i=0;i<gpui::EFFECT_LIMIT;i++)
    {
        gpui::Subscription pending=observation::observe{SourceState,TargetState}(&f.app,f.source,f.target,&ignored_source)!!;pending.cancel()!!;
    }
    check(@fault_is(window_observation::adopt_in{SourceState,TargetState,Owned}(&f.app,f.source,f.target,f.origin,&source,&owned_changed),gpui::CAPACITY) && source.live && trace.owners==1 && !gpui::lookup_current_window(&f.app,f.target.id(&f.app)!!)!!.owner,"Full activation/effect queue preserves caller capture and does not publish association");
    check(!f.app.flush()!!,"Cancelled activation-only batch drains without user callbacks");
    gpui::Subscription[gpui::LIMIT] registrations;
    foreach(&registration : registrations)*registration=window_observation::observe_in{SourceState,TargetState,Payload}(&f.app,f.source,f.target,f.origin,{&trace,0},&changed)!!;
    uint drops=trace.drops;uint clones=trace.clones;
    check(@fault_is(window_observation::clone_in{SourceState,TargetState,Owned}(&f.app,f.source,f.target,f.origin,source,&owned_changed),gpui::CAPACITY) && source.live && trace.owners==1 && trace.drops==drops+1 && trace.clones==clones+1,"Failed cloned admission disposes only its independent clone");
    fail_clone=true;check(@fault_is(window_observation::clone_in{SourceState,TargetState,Owned}(&f.app,f.source,f.target,f.origin,source,&owned_changed),CLONE_FAILED) && source.live && trace.owners==1,"Clone callback fault preserves original capture");fail_clone=false;
    f.app.cancel_subscriptions()!!;(void)f.app.flush()!!;
    current=window_observation::adopt_in{SourceState,TargetState,Owned}(&f.app,f.source,f.target,f.origin,&source,&owned_changed)!!;
    f.target.release()!!;
    check(current.status()!!.phase==gpui::SubscriptionPhase.CANCELLED && !trace.owners && !f.app.flush()!!,"Weak target retirement cancels pending subscription and owned capture without retaining target");
    current.cancel()!!;f.close();mem::free(f);
}
fn void authority_and_route_admission()
{
    Fixture* f=mem::new(Fixture);f.init();Fixture* other=mem::new(Fixture);other.init();Trace trace;Owned payload={&trace,1,true};trace.owners=1;
    check(@fault_is(window_observation::adopt_in{SourceState,TargetState,Owned}(&f.app,f.source,f.target,other.origin,&payload,&owned_changed),gpui::WRONG_APP) && payload.live && !f.app.effect_count && !gpui::lookup_current_window(&f.app,f.target.id(&f.app)!!)!!.owner,"Foreign origin rejects before capture transfer, activation or association publication");
    gpui::CurrentWindowState* routes=gpui::current_window_state(&f.app);
    foreach(i,&entry : routes.entries)*entry={.entity={1,SourceState,1,(ulong)i+1,1},.live=true};
    check(@fault_is(window_observation::adopt_in{SourceState,TargetState,Owned}(&f.app,f.source,f.target,f.origin,&payload,&owned_changed),gpui::CAPACITY) && payload.live && !f.app.effect_count,"Full current-window table rejects atomically before capture transfer");
    routes.entries={};routes.entry_serial=ulong::max;
    check(@fault_is(window_observation::adopt_in{SourceState,TargetState,Owned}(&f.app,f.source,f.target,f.origin,&payload,&owned_changed),gpui::GENERATION_EXHAUSTED) && payload.live && !f.app.effect_count,"Association serial exhaustion preserves caller state and queue");routes.entry_serial=0;
    current=window_observation::adopt_in{SourceState,TargetState,Owned}(&f.app,f.source,f.target,f.origin,&payload,&owned_changed)!!;
    uint thread=f.app.thread;f.app.thread++;
    check(@fault_is(current.status(),gpui::WRONG_THREAD) && @fault_is(current.cancel(),gpui::WRONG_THREAD) && current.app==&f.app,"Subscription status/cancel remain runtime checked in optimized code");f.app.thread=thread;
    current.cancel()!!;check(!trace.owners,"Authority failure did not lose owned capture");f.close();other.close();mem::free(f);mem::free(other);
}
fn void run(){routes_and_activation();ownership_and_faults();generation_and_reentry();owned_event_global_and_dead_registry();admission_and_retirement();authority_and_route_admission();io::printn("V216 window observation activation/routes checked");}
