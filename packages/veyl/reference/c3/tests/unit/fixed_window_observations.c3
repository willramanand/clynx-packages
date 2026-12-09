// CPU retained Windows only; no native window, GPU, IME or accessibility claim.
module fixed_window_observation_checks;
import gpui @public,gpui::entity @public,gpui::emission,gpui::event_values,gpui::window_observer_values,gpui::observation;
import ui,ui::window_observation,ui::window_subscription,ui::view,ui::views @public,ui::windows @public,ui::elements @public,std::io,libc;
alias entity=module gpui::entity;alias windows=module ui::windows;alias views=module ui::views;alias view=module ui::view;alias el=module ui::elements;
struct State {uint value;}
struct Event {uint value;}
struct Root {entity::WeakEntity{State} source;}
struct OtherRoot {uint value;}
struct Trace {uint calls,events,last,drops,owners,clones;bool fail,cancel,remove,mutate;windows::WindowId window;typeid root_type;}
struct Payload {Trace* trace;uint marker;}
struct Owned {Trace* trace;bool live;}
alias Source=entity::Entity{State};alias WeakSource=entity::WeakEntity{State};
alias Capture=window_observer_values::View{Payload};alias OwnedCapture=window_observer_values::View{Owned};
Capture escaped;OwnedCapture escaped_owned;event_values::View{Event} escaped_event;windows::Context escaped_window;gpui::Subscription current;
excuse { CALLBACK_FAILED,CLONE_FAILED }
bool fail_clone;
fn void check(bool value,String message){if(!value){io::eprintfn("FIXED WINDOW OBSERVATIONS FAILED: %s",message);libc::exit(1);}}
macro bool @fault_is(#expression,fault expected){if(catch error=#expression)return error==expected;return false;}
fn void Owned.dispose(&self){if(self.live){self.trace.drops++;self.trace.owners--;*self={};}}
fn Owned? Owned.clone(self){if(fail_clone)return CLONE_FAILED~;self.trace.clones++;self.trace.owners++;return self;}
fn void? render_root(entity::Context{Root} model,el::ComposeContext builder)
{
    (void)model.read()!.source.read(builder.app()!)!;
    (void)builder.add(el::box((el::Key)4,8).width(el::px(10)))!;
}
fn void? render_other(entity::Context{OtherRoot} model,el::ComposeContext builder)
{(void)model.read()!;(void)builder.add(el::box((el::Key)5,8))!;}
struct Fixture
{
    gpui::App app;entity::Store{State} states;entity::Store{Root} roots;entity::Store{OtherRoot} other_roots;
    Source source,target;views::Registry erased;windows::Registry windows;windows::AnyWindowHandle a,b;windows::VisualOrigin origin;
}
fn windows::AnyWindowHandle Fixture.new_window(&self)
{
    entity::Entity{Root} root=self.roots.new({self.source.downgrade()!!})!!;
    view::View{Root} typed=view::adopt{Root}(&self.app,&root,&render_root)!!;
    views::AnyView erased=view::erase{Root}(&self.erased,&typed)!!;
    return self.windows.create(&erased,{0,0,80,50})!!;
}
fn void Fixture.init(&self)
{
    self.app.init()!!;self.states.init(&self.app)!!;self.roots.init(&self.app)!!;self.other_roots.init(&self.app)!!;
    self.source=self.states.new({})!!;self.target=self.states.new({})!!;
    self.erased.init(&self.app)!!;self.windows.init(&self.app)!!;self.a=self.new_window();self.b=self.new_window();
    self.origin=windows::visual_origin(&self.app,self.a)!!;
}
fn void Fixture.replace_root(&self)
{
    entity::Entity{OtherRoot} root=self.other_roots.new({9})!!;
    view::View{OtherRoot} typed=view::adopt{OtherRoot}(&self.app,&root,&render_other)!!;
    views::AnyView erased=view::erase{OtherRoot}(&self.erased,&typed)!!;
    (void)self.a.replace_root(&erased)!!;
}
fn void Fixture.close(&self)
{
    self.app.cancel_subscriptions()!!;self.windows.remove_all()!!;self.windows.close()!!;self.erased.close()!!;
    if(self.source.store)self.source.release()!!;self.target.release()!!;
    self.other_roots.close()!!;self.roots.close()!!;self.states.close()!!;self.app.close()!!;
}
fn void notify(Fixture* f,uint value=1){f.source.@update(&f.app;entity::Context{State} model){model.set({value})!!;}!!;}
fn void emit(Fixture* f,uint value){f.source.@update(&f.app;entity::Context{State} model){emission::emit{State,Event}(model,{value})!!;}!!;}
fn void? changed(Capture capture,WeakSource source,windows::Context window)
{
    Payload payload=capture.read()!;Trace* trace=payload.trace;trace.calls++;trace.last=source.read(window.app()!)!.value;
    windows::Info info=window.info()!;trace.window=info.id;trace.root_type=info.root_type;escaped=capture;escaped_window=window;
    payload.marker++;capture.set(payload)!;
    if(trace.mutate)
    {
        trace.mutate=false;Source owner=source.upgrade()!;defer owner.release()!!;
        owner.@update(window.app()!;entity::Context{State} model){State value=model.read()!!;value.value++;model.set(value)!!;}!;
    }
    if(trace.cancel){current.cancel()!;(void)capture.read()!;}
    if(trace.remove)window.remove_window()!;
    if(trace.fail)return CALLBACK_FAILED~;
}
fn void? event(Capture capture,WeakSource source,event_values::View{Event} event,windows::Context window)
{
    Trace* trace=capture.read()!.trace;trace.events++;trace.last=event.read()!.value;trace.window=window.info()!.id;
    (void)source.read(window.app()!)!;escaped_event=event;
}
fn void? owned_changed(OwnedCapture capture,WeakSource source,windows::Context window)
{
    Owned owned=capture.clone_owned()!;defer owned.dispose();escaped_owned=capture;owned.trace.calls++;
    (void)source.read(window.app()!)!;
    if(owned.trace.cancel){current.cancel()!;Owned extra=capture.clone_owned()!;extra.dispose();}
    if(owned.trace.remove)window.remove_window()!;
    if(owned.trace.fail)return CALLBACK_FAILED~;
}
fn void? owned_event(OwnedCapture capture,WeakSource source,event_values::View{Event} event,windows::Context window)
{Owned owned=capture.clone_owned()!;defer owned.dispose();owned.trace.events++;(void)event.read()!;(void)source.read(window.app()!)!;}
fn void routing_and_activation()
{
    Fixture* f=mem::new(Fixture);f.init();Trace trace;
    (void)f.b.render()!!;gpui::WindowRoute before=gpui::lookup_current_window(&f.app,f.source.id(&f.app)!!)!!;
    notify(f,1);emit(f,2);
    current=window_observation::observe{State,Payload}(&f.app,f.source,f.origin,{&trace,7},&changed)!!;
    gpui::Subscription events=window_subscription::subscribe{State,Event,Payload}(&f.app,f.source,f.origin,{&trace,0},&event)!!;
    check(current.status()!!.phase==gpui::SubscriptionPhase.PENDING && f.app.flush()!!==0 && !trace.calls && !trace.events,"Ordered activation excludes pre-registration notification and event");
    check(gpui::same_window_route(before,gpui::lookup_current_window(&f.app,f.source.id(&f.app)!!)!!),"Fixed registration does not seed or overwrite emitter current Window");
    notify(f,3);check(f.app.flush()!!==1 && trace.last==3 && trace.window.equals(f.a.id),"Emitter current Window B still delivers fixed notification in A");
    check(@fault_is(escaped.read(),gpui::STALE_CONTEXT) && @fault_is(escaped_window.info(),windows::STALE_WINDOW_SCOPE),"Capture and Window callback scopes expire");
    f.replace_root();(void)f.b.render()!!;notify(f,4);
    check(f.app.flush()!!==1 && trace.window.equals(f.a.id) && trace.root_type==OtherRoot,"Root type replacement preserves fixed Window identity and resolves current root type");
    emit(f,17);check(f.app.flush()!!==1 && trace.events==1 && trace.last==17 && trace.window.equals(f.a.id),"Typed event uses fixed registration Window after root replacement");
    check(@fault_is(escaped_event.read(),gpui::STALE_EVENT),"Event view expires after delivery");
    f.a.remove()!!;check(current.status()!!.phase==gpui::SubscriptionPhase.CANCELLED && events.status()!!.phase==gpui::SubscriptionPhase.CANCELLED,"Fixed Window retirement eagerly cancels both registrations");
    windows::AnyWindowHandle reused=f.new_window();check(reused.id.slot==f.a.id.slot && !reused.id.equals(f.a.id),"Window slot reuse has a distinct generation");
    notify(f,5);emit(f,18);check(f.app.flush()!!==0 && trace.calls==2 && trace.events==1,"Retired fixed identity cannot attach to replacement Window");
    current.cancel()!!;events.cancel()!!;f.close();mem::free(f);
}
fn void ownership_and_retirement()
{
    Fixture* f=mem::new(Fixture);f.init();Trace trace;trace.owners=1;Owned payload={&trace,true};
    current=window_observation::adopt{State,Owned}(&f.app,f.source,f.origin,&payload,&owned_changed)!!;
    check(!payload.live && trace.owners==1,"Adopt transfers one capture owner after complete admission");
    notify(f);check(f.app.flush()!!==1 && trace.calls==1 && trace.clones==1 && trace.owners==1,"Callback source is readable and capture clone releases independently");
    check(@fault_is(escaped_owned.clone_owned(),gpui::STALE_CONTEXT),"Owned capture clone rejects expired scope");
    gpui::Subscription cancelled=current;trace.cancel=true;notify(f);check(f.app.flush()!!==1 && cancelled.status()!!.phase==gpui::SubscriptionPhase.CANCELLED && !trace.owners,"Self cancellation preserves running capture until callback exit");
    payload={&trace,true};trace.owners++;trace.cancel=false;
    current=window_observation::clone_owned{State,Owned}(&f.app,f.source,f.origin,payload,&owned_changed)!!;
    check(payload.live && trace.owners==2,"Explicit clone preserves caller owner");current.cancel()!!;payload.dispose();
    Trace delivered;delivered.owners=1;Owned delivered_payload={&delivered,true};
    gpui::Subscription delivered_event=window_subscription::clone_owned{State,Event,Owned}(&f.app,f.source,f.origin,delivered_payload,&owned_event)!!;
    emit(f,8);check(f.app.flush()!!==1 && delivered.events==1 && delivered.owners==2,"Owned event clone delivers using scoped typed event and independent capture owner");
    delivered_event.cancel()!!;delivered_payload.dispose();check(!delivered.owners,"Owned event caller and subscription release independently");
    payload={&trace,true};trace.owners++;
    current=window_observation::adopt{State,Owned}(&f.app,f.source,f.origin,&payload,&owned_changed)!!;
    Trace second;second.owners=1;Owned event_payload={&second,true};
    gpui::Subscription events=window_subscription::adopt{State,Event,Owned}(&f.app,f.source,f.origin,&event_payload,&owned_event)!!;
    f.source.release()!!;
    check(!trace.owners && !second.owners && current.status()!!.phase==gpui::SubscriptionPhase.CANCELLED && events.status()!!.phase==gpui::SubscriptionPhase.CANCELLED,"Source retirement cancels pending typed observers without retaining source");
    check(f.app.flush()!!==0,"Stale activation tokens cannot reactivate retired source registrations");
    current.cancel()!!;events.cancel()!!;f.close();mem::free(f);
}
fn void faults_and_unavailable()
{
    Fixture* f=mem::new(Fixture);f.init();Trace bad,good;bad.fail=true;
    Trace mutation;mutation.mutate=true;
    current=window_observation::observe{State,Payload}(&f.app,f.source,f.origin,{&mutation,0},&changed)!!;
    notify(f,5);check(f.app.flush()!!==1 && f.source.read(&f.app)!!.value==6 && mutation.calls==1,"Capture authority does not exclusively borrow emitter state during callback update");
    check(f.app.flush()!!==1 && mutation.calls==2 && mutation.last==6,"Callback emitter update queues the next effect cycle");current.cancel()!!;
    current=window_observation::observe{State,Payload}(&f.app,f.source,f.origin,{&bad,0},&changed)!!;
    gpui::Subscription other=window_observation::observe{State,Payload}(&f.app,f.source,f.origin,{&good,0},&changed)!!;
    notify(f);check(@fault_is(f.app.flush(),CALLBACK_FAILED) && bad.calls==1 && good.calls==1 && !f.app.active_scopes && !f.app.current_windows.depth && !f.app.flushing,"Callback fault cleans capture/Window scopes and remaining observer still executes");
    current.cancel()!!;other.cancel()!!;
    Trace busy;busy.owners=1;Owned payload={&busy,true};
    current=window_observation::adopt{State,Owned}(&f.app,f.source,f.origin,&payload,&owned_changed)!!;
    windows::Record* record=windows::access(f.a)!!;record.desktop_busy=true;notify(f);
    check(f.app.flush()!!==1 && !busy.calls && !busy.owners && current.status()!!.phase==gpui::SubscriptionPhase.CANCELLED,"Unavailable fixed Window cancels notification and drops capture");record.desktop_busy=false;current.cancel()!!;
    Trace busy_event;busy_event.owners=1;Owned event_payload={&busy_event,true};
    gpui::Subscription events=window_subscription::adopt{State,Event,Owned}(&f.app,f.source,f.origin,&event_payload,&owned_event)!!;
    record.desktop_busy=true;emit(f,3);check(f.app.flush()!!==1 && !busy_event.events && !busy_event.owners && events.status()!!.phase==gpui::SubscriptionPhase.CANCELLED,"Unavailable fixed Window cancels typed event and drops capture");record.desktop_busy=false;events.cancel()!!;
    Trace removal;removal.remove=true;
    current=window_observation::observe{State,Payload}(&f.app,f.source,f.origin,{&removal,0},&changed)!!;
    notify(f);check(f.app.flush()!!==1 && removal.calls==1 && current.status()!!.phase==gpui::SubscriptionPhase.CANCELLED && @fault_is(f.a.info(),windows::STALE_WINDOW) && !f.app.active_scopes && !f.app.current_windows.depth,"Callback Window removal retires registration after checked scopes exit");
    current.cancel()!!;f.close();mem::free(f);
}
fn void? ordinary_changed(WeakSource source,entity::Context{State} target)
{State state=target.read()!;state.value++;target.set(state)!;(void)source.read(target.app()!)!;}
fn void admission_and_slot_reuse()
{
    Fixture* f=mem::new(Fixture);f.init();Fixture* foreign=mem::new(Fixture);foreign.init();Trace trace;trace.owners=1;Owned payload={&trace,true};
    check(@fault_is(window_observation::adopt{State,Owned}(&f.app,f.source,foreign.origin,&payload,&owned_changed),gpui::WRONG_APP) && payload.live && !f.app.effect_count,"Foreign origin rejects before payload transfer or activation");
    f.app.effect_count=gpui::EFFECT_LIMIT;
    check(@fault_is(window_observation::adopt{State,Owned}(&f.app,f.source,f.origin,&payload,&owned_changed),gpui::CAPACITY) && payload.live && trace.owners==1,"Effect capacity rejects before owned capture transfer");f.app.effect_count=0;
    fail_clone=true;check(@fault_is(window_observation::clone_owned{State,Owned}(&f.app,f.source,f.origin,payload,&owned_changed),CLONE_FAILED) && trace.owners==1,"Failed explicit clone keeps caller owner");fail_clone=false;
    current=window_observation::adopt{State,Owned}(&f.app,f.source,f.origin,&payload,&owned_changed)!!;uint slot=current.slot;current.cancel()!!;
    gpui::Subscription ordinary=observation::observe{State,State}(&f.app,f.source,f.target,&ordinary_changed)!!;
    check(ordinary.slot==slot && !f.app.observers[slot-1].lifecycle_route.owner,"Ordinary observer reuse clears former fixed Window route");
    f.a.remove()!!;notify(f);check(f.app.flush()!!==1 && f.target.read(&f.app)!!.value==1 && ordinary.status()!!.phase==gpui::SubscriptionPhase.ACTIVE,"Retiring former fixed Window does not cancel reused ordinary observer");
    payload={&trace,true};trace.owners++;uint effects=f.app.effect_count;
    check(@fault_is(window_subscription::adopt{State,Event,Owned}(&f.app,f.source,f.origin,&payload,&owned_event),windows::STALE_WINDOW) && payload.live && f.app.effect_count==effects,"Stale fixed origin rejects event adoption without transfer or queued activation");
    payload.dispose();ordinary.cancel()!!;f.close();foreign.close();mem::free(f);mem::free(foreign);
}
fn void run(){routing_and_activation();ownership_and_retirement();faults_and_unavailable();admission_and_slot_reuse();io::printn("Fixed Window observe/subscribe activation, identity, captures and retirement checked");}
