module keystroke_observation_checks;
import gpui @public,gpui::entity @public,gpui::keystroke_observation,gpui::keystroke_values,gpui::lifecycle_values;
import ui,ui::windows @public,ui::window @public,ui::window::keys,ui::elements @public,input,input::bindings,input::keyboard;
import window_observation_checks @public,key_consumer_checks @public,tree_chord_checks,ownership,std::io,libc;
alias fakes=module window_observation_checks;alias consumer=module key_consumer_checks;alias windows=module ui::windows;alias b=module input::bindings;
struct Trace
{
    uint calls,drops,clones,owners;uint[512] tags;windows::WindowId[512] windows;windows::KeystrokeInfo[512] infos;
    windows::KeystrokeSnapshot last;bool fail,cancel;windows::AnyWindowHandle remove_other;windows::Registry* free_registry;
}
struct Payload {Trace* trace;uint tag;}
struct Owned {Trace* trace;bool live;}
alias Capture=lifecycle_values::View{Payload};
keystroke_values::View escaped;gpui::Subscription current;excuse {EXPECTED_REPORT_FAULT,EXPECTED_CONSUMER_FAULT,EXPECTED_CLONE_FAULT}
fn void check(bool value,String message){if(!value){io::eprintfn("KEYSTROKE REPORT FAILED: %s",message);libc::exit(1);}}
macro bool @fault_is(#expression,fault expected){if(catch error=#expression)return error==expected;return false;}
fn void Owned.dispose(&self){if(self.live){self.trace.drops++;self.trace.owners--;*self={};}}
fn Owned? Owned.clone(self){if(self.trace.fail)return EXPECTED_CLONE_FAULT~;self.trace.clones++;self.trace.owners++;return self;}
fn void? record_report(Capture capture,keystroke_values::View report,windows::Context window)
{
    Payload value=capture.read()!;Trace* trace=value.trace;uint index=trace.calls++;
    trace.tags[index]=value.tag;trace.windows[index]=window.info()!.id;trace.infos[index]=report.info()!;report.snapshot(&trace.last)!;escaped=report;
    check(trace.last.contexts.valid() && trace.last.info.keystroke.valid(),"Report copies valid actual stroke and context values");
    if(trace.cancel){current.cancel()!;(void)capture.read()!;(void)report.info()!;}
    if(trace.remove_other.registry)
    {
        trace.remove_other.remove()!;trace.remove_other={};
        if(trace.free_registry){trace.free_registry.close()!;mem::free(trace.free_registry);trace.free_registry=null;}
    }
    if(trace.fail)return EXPECTED_REPORT_FAULT~;
}
fn void? reported(Capture capture,keystroke_values::View report,entity::Context{fakes::TargetState} model,windows::Context window)
{(void)model.read()!;record_report(capture,report,window)!;}
fn void? reported_root(Capture capture,keystroke_values::View report,entity::Context{fakes::Root} model,windows::Context window)
{(void)model.read()!;record_report(capture,report,window)!;}
fn void? reported_owned(lifecycle_values::View{Owned} capture,keystroke_values::View report,entity::Context{fakes::TargetState} model,windows::Context window)
{Owned value=capture.clone_owned()!;value.trace.calls++;value.dispose();(void)report.info()!;}
fn gpui::Subscription watch(fakes::Fixture* f,Trace* trace,uint tag=1)
{return keystroke_observation::observe{fakes::TargetState,Payload}(&f.app,f.target,{trace,tag},&reported)!!;}
fn void send(fakes::Fixture* f,b::Keymap* map,input::Key key,ulong now,input::Modifiers modifiers=(input::Modifiers)0,consumer::Mode mode=consumer::Mode.NORMAL)
{consumer::Trace trace;(void)consumer::dispatch(f,map,consumer::down(key,modifiers),now,&trace,mode)!!;}
fn void copied_order_and_outcomes()
{
    fakes::Fixture* f=consumer::fixture();Trace* trace=mem::new(Trace);defer mem::free(trace);b::Keymap map;
    current=watch(f,trace);check(current.status()!!.phase==gpui::SubscriptionPhase.ACTIVE && !f.app.effect_count,"Global registration is immediate without an initial report or Window argument");
    send(f,&map,input::Key.F8,0);gpui::Subscription late=watch(f,trace,2);
    tree_chord_checks::build(&windows::access(f.a)!!.tree,true,(b::Context)77);
    check(!trace.calls && f.app.flush()!!==1 && trace.calls==1 && trace.tags[0]==1 && trace.last.contexts.storage[0].numeric==(b::Context)1,"Publication cutoff excludes later registration and copied contexts survive a new frame");
    check(@fault_is(escaped.info(),gpui::STALE_CONTEXT),"Report view expires after its callback scope");
    send(f,&map,input::Key.F9,1);check(f.app.flush()!!==2 && trace.calls==3 && trace.infos[1].keystroke.key.value()!!=="f9" && !trace.infos[1].action,"Recognized raw key reports None action to both active registrations");
    (void)map.bind({input::Key.F5,input::CONTROL},(ui::Action)1)!!;
    send(f,&map,input::Key.F5,2,input::CONTROL);check(f.app.flush()!!==2 && trace.infos[3].action==(ui::Action)1,"Only actually accepted binding action is associated with its keystroke");(void)f.app.flush()!!;
    send(f,&map,input::Key.F5,3,input::CONTROL,consumer::Mode.PROPAGATE);check(f.app.flush()!!==2 && !trace.infos[5].action,"Propagated binding becomes real raw fallback without fabricated action acceptance");
    uint calls=trace.calls;send(f,&map,input::Key.F8,4,(input::Modifiers)0,consumer::Mode.STOP_RAW);send(f,&map,input::Key.F8,5,(input::Modifiers)0,consumer::Mode.STOP_INTERCEPT);
    consumer::Trace body;(void)consumer::dispatch(f,&map,{.kind=input::Kind.KEY_UP,.key=input::Key.F8},6,&body)!!;
    check(!f.app.flush()!! && trace.calls==calls && !f.app.window_lifecycle.keys.live && !f.app.window_lifecycle.keys.reserved,"Stopped raw/intercepted keys and ordinary key-up emit no report and release unused reservation");
    (void)consumer::dispatch(f,&map,{.kind=input::Kind.MODIFIERS_CHANGED,.modifiers=input::SHIFT},7,&body)!!;
    (void)consumer::dispatch(f,&map,{.kind=input::Kind.MODIFIERS_CHANGED},8,&body)!!;
    check(f.app.flush()!!==2 && trace.infos[calls].keystroke.key.value()!!=="shift" && !trace.infos[calls].action,"Recognized standalone modifier release is reported once without fabricating a native key-up report");
    current.cancel()!!;late.cancel()!!;f.close();mem::free(f);
}
fn void event_window_and_retirement()
{
    fakes::Fixture* f=consumer::fixture();Trace* trace=mem::new(Trace);defer mem::free(trace);b::Keymap map;
    ui::window::WindowHandle{fakes::Root} root_window=ui::window::downcast{fakes::Root}(f.b)!!;
    entity::Entity{fakes::Root} target=root_window.entity(&f.app)!!;
    gpui::Subscription token=keystroke_observation::observe{fakes::Root,Payload}(&f.app,target,{trace,1},&reported_root)!!;target.release()!!;
    send(f,&map,input::Key.F8,0);check(f.app.flush()!!==1 && trace.windows[0].equals(f.a.id),"Observer for a model rooted in B receives actual event Window A");
    send(f,&map,input::Key.F9,1);f.a.remove()!!;
    check(!f.app.flush()!! && trace.calls==1 && token.status()!!.phase==gpui::SubscriptionPhase.ACTIVE,"Event Window retirement drops its queued reports without cancelling App-global subscription");
    f.a=f.new_window();tree_chord_checks::build(&windows::access(f.a)!!.tree);send(f,&map,input::Key.F10,2);
    check(f.app.flush()!!==1 && trace.windows[1].equals(f.a.id),"Global subscription continues on a replacement event Window");f.close();mem::free(f);
}
fn void inflight_retirement()
{
    fakes::Fixture* f=consumer::fixture();Trace* trace=mem::new(Trace);defer mem::free(trace);b::Keymap map;gpui::Subscription token=watch(f,trace);
    windows::Registry* other=mem::new(windows::Registry);other.init(&f.app)!!;windows::AnyWindowHandle c=f.new_window(other);tree_chord_checks::build(&windows::access(c)!!.tree);
    send(f,&map,input::Key.F8,0);windows::AnyWindowHandle a=f.a;f.a=c;send(f,&map,input::Key.F9,1);f.a=a;
    trace.remove_other=c;trace.free_registry=other;
    check(f.app.flush()!!==1 && trace.calls==1 && token.status()!!.phase==gpui::SubscriptionPhase.ACTIVE && !f.app.window_lifecycle.keys.live,"Retirement marks in-flight report before its Registry header is closed/freed, preserving global observer");f.close();mem::free(f);
}
fn windows::KeyDispatchResult? late_registration(fakes::Fixture* f,b::Keymap* map,Trace* trace)
{
    return keys::@dispatch{fakes::TargetState}(f.a,f.target,map,consumer::down(input::Key.F8),0;windows::KeyStep step,windows::KeyControl control,entity::Context{fakes::TargetState} model,windows::Context window)
    {if(step.phase==windows::KeyPhase.INTERCEPT)current=keystroke_observation::observe{fakes::TargetState,Payload}(&f.app,f.target,{trace,1},&reported)!;};
}
fn void registration_and_capture_ownership()
{
    fakes::Fixture* f=consumer::fixture();Trace* trace=mem::new(Trace);defer mem::free(trace);b::Keymap map;
    (void)late_registration(f,&map,trace)!!;check(f.app.flush()!!==1 && trace.calls==1,"First global observer registered inside interceptor reserves remaining delivery before adoption");
    trace.cancel=true;send(f,&map,input::Key.F9,1);check(f.app.flush()!!==1 && !current.app,"Self cancellation keeps report and capture views valid until callback exits");trace.cancel=false;
    Owned value={trace,true};trace.owners=1;
    gpui::Subscription owned=keystroke_observation::adopt{fakes::TargetState,Owned}(&f.app,f.target,&value,&reported_owned)!!;
    check(!value.live,"Adopt transfers disposable observer capture only after successful admission");trace.fail=true;
    check(@fault_is(keystroke_observation::clone{fakes::TargetState,Owned}(&f.app,f.target,(Owned){trace,true},&reported_owned),EXPECTED_CLONE_FAULT),"Explicit clone failure preserves ownership");trace.fail=false;
    send(f,&map,input::Key.F10,2);(void)f.app.flush()!!;owned.cancel()!!;check(trace.clones==1 && trace.drops==2 && !trace.owners,"Callback clone and adopted capture each release once");f.close();mem::free(f);
}
fn windows::KeyDispatchResult? fail_fresh_raw(fakes::Fixture* f,b::Keymap* map,ulong now)
{
    return keys::@dispatch{fakes::TargetState}(f.a,f.target,map,consumer::down(input::Key.F8),now;windows::KeyStep step,windows::KeyControl control,entity::Context{fakes::TargetState} model,windows::Context window)
    {if(step.phase==windows::KeyPhase.RAW)return EXPECTED_CONSUMER_FAULT~;};
}
fn windows::KeyDispatchResult? expire_in_borrow(fakes::Fixture* f,b::Keymap* map)
{
    return keys::@expire{fakes::TargetState}(f.a,f.target,map,1000;windows::KeyStep step,windows::KeyControl control,entity::Context{fakes::TargetState} model,windows::Context window){};
}
fn void borrowed_target_preflight()
{
    fakes::Fixture* f=consumer::fixture();Trace* trace=mem::new(Trace);defer mem::free(trace);b::Keymap map;gpui::Subscription token=watch(f,trace);
    b::Stroke[2] sequence={{input::Key.K,input::CONTROL},{input::Key.R,input::CONTROL}};
    (void)map.bind(sequence[0],(ui::Action)1)!!;(void)map.bind_sequence(sequence[..],(ui::Action)2)!!;send(f,&map,input::Key.K,0,input::CONTROL);
    f.target.@update(&f.app;entity::Context{fakes::TargetState} outer)
    {
        check(@fault_is(expire_in_borrow(f,&map),gpui::BORROW_CONFLICT) && windows::access(f.a)!!.tree.chord_status(1000)!!.count==1,"Borrowed target must reject before consuming pending expiry authority");
    }!!;
    check(!f.app.window_lifecycle.keys.queued && !f.app.window_lifecycle.keys.reserved,"Borrow preflight failure publishes nothing and releases report reservation");f.close();mem::free(f);
}
fn void faults_and_completed_work()
{
    fakes::Fixture* f=consumer::fixture();Trace* trace=mem::new(Trace);defer mem::free(trace);b::Keymap map;gpui::Subscription token=watch(f,trace);
    b::Stroke[2] sequence={{input::Key.K,input::CONTROL},{input::Key.R,input::CONTROL}};
    (void)map.bind(sequence[0],(ui::Action)1)!!;(void)map.bind_sequence(sequence[..],(ui::Action)2)!!;
    send(f,&map,input::Key.K,0,input::CONTROL);check(!f.app.window_lifecycle.keys.queued,"Pending prefix emits no completed-key report");
    check(@fault_is(fail_fresh_raw(f,&map,1),EXPECTED_CONSUMER_FAULT) && f.app.window_lifecycle.keys.queued==1 && !f.app.window_lifecycle.keys.reserved,"Completed fallback report survives later handler fault; incomplete fresh raw stage emits none");
    check(f.app.flush()!!==1 && trace.infos[0].action==(ui::Action)1 && trace.infos[0].keystroke.key.value()!!=="k","Retained report names actual buffered cause and accepted action");
    gpui::Subscription second=watch(f,trace,2);trace.fail=true;send(f,&map,input::Key.F9,2);
    check(@fault_is(f.app.flush(),EXPECTED_REPORT_FAULT) && trace.calls==3 && !f.app.window_lifecycle.keys.live,"Observer faults continue recipients and free all delivered packets");trace.fail=false;
    f.close();mem::free(f);
}
fn void pressure_and_serial()
{
    fakes::Fixture* f=consumer::fixture();Trace* trace=mem::new(Trace);defer mem::free(trace);b::Keymap map;gpui::Subscription token=watch(f,trace);
    for(uint i=0;i<gpui::KEY_REPORT_LIMIT;i++)send(f,&map,input::Key.F8,i);
    consumer::Trace body;
    check(@fault_is(consumer::dispatch(f,&map,consumer::down(input::Key.F9),gpui::KEY_REPORT_LIMIT,&body),gpui::CAPACITY) && !body.intercepts && !windows::access(f.a)!!.tree.state.key_consumer,"Full copied-report pool rejects before callbacks or input mutation");
    check(f.app.flush()!!==gpui::KEY_REPORT_LIMIT && trace.calls==gpui::KEY_REPORT_LIMIT && !f.app.window_lifecycle.keys.live,"All reserved reports deliver in bounded normal-stack batch and release their storage");
    b::Stroke[2] sequence={{input::Key.K,input::CONTROL},{input::Key.R,input::CONTROL}};
    (void)map.bind(sequence[0],(ui::Action)1)!!;(void)map.bind_sequence(sequence[..],(ui::Action)2)!!;
    for(uint i=0;i<gpui::KEY_REPORT_LIMIT-1;i++)send(f,&map,input::Key.F8,300+(ulong)i);
    send(f,&map,input::Key.K,600,input::CONTROL);
    check(@fault_is(consumer::dispatch(f,&map,consumer::down(input::Key.F9),601,&body),gpui::CAPACITY) && windows::access(f.a)!!.tree.chord_status(601)!!.count==1,"Worst-case replay batch capacity is reserved before changing pending resolver authority");
    f.app.discard_keystrokes()!!;send(f,&map,input::Key.F9,601);check(f.app.flush()!!==2,"Retry after capacity release delivers one real fallback and the fresh key once");(void)f.app.flush()!!;
    ulong saved=f.app.window_lifecycle.keys.serial;f.app.window_lifecycle.keys.serial=ulong::max;
    check(@fault_is(consumer::dispatch(f,&map,consumer::down(input::Key.F9),1000,&body),gpui::GENERATION_EXHAUSTED) && !body.intercepts,"Serial exhaustion rejects before dispatch");f.app.window_lifecycle.keys.serial=saved;
    send(f,&map,input::Key.F10,1001);f.app.discard_keystrokes()!!;
    check(!f.app.window_lifecycle.keys.live && !f.app.flush()!! && trace.calls==gpui::KEY_REPORT_LIMIT+2,"Explicit discard releases queued packets without cancelling observer");f.close();mem::free(f);
}
fn void layout_preflight()
{
    fakes::Fixture* f=consumer::fixture();Trace* trace=mem::new(Trace);defer mem::free(trace);b::Keymap* map=mem::new(b::Keymap);defer mem::free(map);gpui::Subscription token=watch(f,trace);
    consumer::Trace body;
    check(@fault_is(consumer::dispatch(f,map,consumer::down(input::Key.OEM_1,input::CONTROL),0,&body),input::keyboard::UNAVAILABLE) && !body.intercepts && !f.app.window_lifecycle.keys.live,"Missing logical layout evidence rejects before handlers when reporting is observable");
    input::keyboard::Entry[1] entries={{input::Key.OEM_1,input::keyboard::label("oe")!!,input::keyboard::label("ae")!!,false,false}};
    input::keyboard::snapshot("copied-layout",entries[..],&map.keyboard)!!;map.has_keyboard=true;
    send(f,map,input::Key.OEM_1,0,input::CONTROL|input::SHIFT);map.keyboard.storage[0].shifted=input::keyboard::label("changed")!!;
    check(f.app.flush()!!==1 && trace.infos[0].keystroke.key.value()!!=="ae" && trace.infos[0].keystroke.modifiers==input::CONTROL,"Report copies actual captured shifted layout label instead of a later map replacement or US assumption");f.close();mem::free(f);
}
fn void run(){copied_order_and_outcomes();event_window_and_retirement();inflight_retirement();registration_and_capture_ownership();borrowed_target_preflight();faults_and_completed_work();pressure_and_serial();layout_preflight();io::printn("App-global resolved-keystroke observation checks passed");}
