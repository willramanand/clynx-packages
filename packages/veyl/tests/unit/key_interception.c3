module key_interception_checks;
import gpui @public,gpui::keystroke_interception,gpui::key_intercept_capture,gpui::key_intercept_values;
import gpui::app_keystroke_observation,app_keystroke_checks @public;
import ui,ui::windows @public,input,input::bindings,key_consumer_checks @public,window_observation_checks @public,tree_chord_checks,std::io,libc;
alias consumer=module key_consumer_checks;alias fakes=module window_observation_checks;alias windows=module ui::windows;
enum Mode {PASS,STOP,PROPAGATE,FAIL,CANCEL,RETIRE,REGISTER,REENTER}
struct Trace {uint calls,drops,clones,owners;uint[128] tags;bool registered,retired;windows::KeystrokeInfo info;fakes::Fixture* fixture;input::bindings::Keymap* map;}
struct Payload {Trace* trace;uint tag;Mode mode;}
struct Owned {Trace* trace;bool live;}
alias Capture=key_intercept_capture::View{Payload};
Capture escaped;key_intercept_values::View escaped_event;windows::KeyControl escaped_control;gpui::Subscription current,late;excuse {EXPECTED_INTERCEPT_FAULT}
fn void check(bool value,String message){if(!value){io::eprintfn("KEY INTERCEPTION FAILED: %s",message);libc::exit(1);}}
macro bool @fault_is(#expression,fault expected){if(catch error=#expression)return error==expected;return false;}
fn void Owned.dispose(&self){if(self.live){self.trace.drops++;self.trace.owners--;*self={};}}
fn Owned? Owned.clone(self){self.trace.clones++;self.trace.owners++;return self;}
fn void? callback(Capture capture,key_intercept_values::View event,windows::KeyControl control,gpui::App* app,windows::Context window)
{
    Payload payload=capture.read()!;Trace* trace=payload.trace;trace.tags[trace.calls++]=payload.tag;trace.info=event.info()!;
    escaped=capture;escaped_event=event;escaped_control=control;
    check(!trace.info.action && trace.info.keystroke.valid(),"Registered interceptor sees real received stroke before action resolution");
    check(@fault_is(app.flush(),gpui::BORROW_CONFLICT),"Synchronous interceptor cannot flush through its active Window scope");
    check(@fault_is(control.prevent_default(),windows::INVALID_KEY_CONSUMER),"Interceptor control cannot impersonate raw default authority");
    switch(payload.mode)
    {
        case Mode.STOP:control.stop_propagation()!;
        case Mode.PROPAGATE:control.propagate()!;
        case Mode.FAIL:return EXPECTED_INTERCEPT_FAULT~;
        case Mode.CANCEL:current.cancel()!;(void)capture.read()!;(void)event.info()!;control.propagate()!;
        case Mode.RETIRE:if(!trace.retired){trace.retired=true;window.remove_window()!;}
        case Mode.REGISTER:
            if(!trace.registered){trace.registered=true;late=keystroke_interception::intercept{Payload}(app,{trace,99,Mode.PASS},&callback)!;}
        case Mode.REENTER:
            windows::AnyWindowHandle saved=trace.fixture.a;trace.fixture.a=trace.fixture.b;defer trace.fixture.a=saved;
            consumer::Trace body;
            check(@fault_is(consumer::dispatch(trace.fixture,trace.map,consumer::down(input::Key.F9),50,&body),gpui::KEY_INTERCEPT_BUSY) && !body.intercepts,"Nested interception rejects before callbacks or input mutation");
            (void)event.info()!;control.propagate()!;
        default:
    }
}
fn void? owned_callback(key_intercept_capture::View{Owned} capture,key_intercept_values::View event,windows::KeyControl control,gpui::App* app,windows::Context window)
{Owned value=capture.clone_owned()!;value.trace.calls++;value.dispose();(void)event.info()!;}
fn gpui::Subscription watch(fakes::Fixture* f,Trace* trace,uint tag,Mode mode)
{return keystroke_interception::intercept{Payload}(&f.app,{trace,tag,mode},&callback)!!;}
fn void app_owned_without_entity()
{
    gpui::App* app=mem::new(gpui::App);app.init()!!;Trace* trace=mem::new(Trace);trace.owners=1;Owned value={trace,true};
    gpui::Subscription token=keystroke_interception::adopt{Owned}(app,&value,&owned_callback)!!;
    check(!value.live && !app.live_entities && !app.live_stores,"App interceptor adopts without an entity/store owner");
    app.close()!!;check(trace.drops==1 && !trace.owners,"App close disposes standalone interceptor capture exactly once");mem::free(trace);mem::free(app);
}
fn void order_stop_and_reports()
{
    fakes::Fixture* f=consumer::fixture();Trace* trace=mem::new(Trace);defer mem::free(trace);input::bindings::Keymap map;consumer::Trace body;
    app_keystroke_checks::Trace* reports=mem::new(app_keystroke_checks::Trace);defer mem::free(reports);
    gpui::Subscription observer=app_keystroke_observation::observe{app_keystroke_checks::Payload}(&f.app,{reports,1},&app_keystroke_checks::reported)!!;
    (void)map.bind({input::Key.F5,input::CONTROL},(ui::Action)1)!!;
    gpui::Subscription first=watch(f,trace,1,Mode.STOP);gpui::Subscription second=watch(f,trace,2,Mode.PASS);
    windows::KeyDispatchResult result=consumer::dispatch(f,&map,consumer::down(input::Key.F5,input::CONTROL),0,&body)!!;
    check(trace.calls==2 && trace.tags[0]==1 && trace.tags[1]==2 && result.consumed && !result.commands && !result.raw_steps && !body.intercepts && !f.app.flush()!! && !reports.calls,"All registered callbacks observe in order after a stop, then binding/raw/lexical stages and post reports are suppressed");
    check(@fault_is(escaped.read(),gpui::STALE_KEY_INTERCEPT) && @fault_is(escaped_event.info(),gpui::STALE_KEY_INTERCEPT) && @fault_is(escaped_control.propagate(),gpui::STALE_KEY_INTERCEPT),"Capture, event and propagation control expire after interception");
    gpui::Subscription third=watch(f,trace,3,Mode.PROPAGATE);
    result=consumer::dispatch(f,&map,consumer::down(input::Key.F5,input::CONTROL),1,&body)!!;
    check(result.commands==1 && body.intercepts==1 && f.app.flush()!!==1 && reports.snapshot.info.action==(ui::Action)1,"Later propagation restores actual action routing and completed report");(void)f.app.flush()!!;
    uint calls=trace.calls;(void)consumer::dispatch(f,&map,{.kind=input::Kind.KEY_UP,.key=input::Key.F5},2,&body)!!;
    check(trace.calls==calls,"Ordinary key-up does not fabricate a registered keystroke interception");f.close();mem::free(f);
}
fn void registration_retirement_and_ownership()
{
    fakes::Fixture* f=consumer::fixture();Trace* trace=mem::new(Trace);defer mem::free(trace);input::bindings::Keymap map;consumer::Trace body;
    current=watch(f,trace,1,Mode.REGISTER);(void)consumer::dispatch(f,&map,consumer::down(input::Key.F8),0,&body)!!;
    check(trace.calls==1,"Interceptor registered during dispatch is excluded from captured callback order");
    (void)consumer::dispatch(f,&map,consumer::down(input::Key.F8),1,&body)!!;check(trace.calls==3 && trace.tags[2]==99,"New interceptor participates in next input");current.cancel()!!;late.cancel()!!;
    current=watch(f,trace,2,Mode.CANCEL);(void)consumer::dispatch(f,&map,consumer::down(input::Key.F9),2,&body)!!;
    check(!current.app && @fault_is(escaped_event.info(),gpui::STALE_KEY_INTERCEPT),"Self cancellation keeps current data valid then expires it");
    Owned payload={trace,true};trace.owners=1;current=keystroke_interception::adopt{Owned}(&f.app,&payload,&owned_callback)!!;
    (void)consumer::dispatch(f,&map,consumer::down(input::Key.F10),3,&body)!!;current.cancel()!!;
    check(!payload.live && trace.clones==1 && trace.drops==2 && !trace.owners,"Explicit interceptor capture adoption, callback clone and disposal balance");
    current=watch(f,trace,3,Mode.RETIRE);windows::KeyDispatchResult result=consumer::dispatch(f,&map,consumer::down(input::Key.F11),4,&body)!!;
    check(result.retired && current.status()!!.phase==gpui::SubscriptionPhase.ACTIVE,"Window retirement leaves App-global interceptor active");
    f.a=f.new_window();tree_chord_checks::build(&windows::access(f.a)!!.tree);
    result=consumer::dispatch(f,&map,consumer::down(input::Key.F12),5,&body)!!;check(!result.retired,"Interceptor continues on replacement event Window");f.close();mem::free(f);
}
fn void modifiers_faults_and_reentry()
{
    fakes::Fixture* f=consumer::fixture();tree_chord_checks::build(&windows::access(f.b)!!.tree);
    Trace* trace=mem::new(Trace);defer mem::free(trace);input::bindings::Keymap map;consumer::Trace body;
    trace.fixture=f;trace.map=&map;
    (void)map.bind({input::Key.MODIFIER_SHIFT,(input::Modifiers)0},(ui::Action)1)!!;
    current=watch(f,trace,1,Mode.STOP);
    (void)consumer::dispatch(f,&map,{.kind=input::Kind.MODIFIERS_CHANGED,.modifiers=input::SHIFT},0,&body)!!;
    windows::KeyDispatchResult result=consumer::dispatch(f,&map,{.kind=input::Kind.MODIFIERS_CHANGED},1,&body)!!;
    check(trace.calls==1 && trace.info.keystroke.key.value()!!=="shift" && result.consumed && !result.commands,"Standalone modifier release is intercepted before its binding");current.cancel()!!;
    current=watch(f,trace,2,Mode.FAIL);
    (void)consumer::dispatch(f,&map,{.kind=input::Kind.MODIFIERS_CHANGED,.modifiers=input::SHIFT},2,&body)!!;
    check(@fault_is(consumer::dispatch(f,&map,consumer::down(input::Key.F8,input::SHIFT),3,&body),EXPECTED_INTERCEPT_FAULT) && !f.app.window_lifecycle.keys.intercept && !windows::access(f.a)!!.tree.state.key_consumer,"Interceptor fault unwinds frame, subscription running state and consumer");
    current.cancel()!!;result=consumer::dispatch(f,&map,{.kind=input::Kind.MODIFIERS_CHANGED},4,&body)!!;
    check(!result.commands,"Faulted intercepted ordinary key still prevents phantom standalone modifier binding");
    current=watch(f,trace,3,Mode.REENTER);(void)consumer::dispatch(f,&map,consumer::down(input::Key.F8),5,&body)!!;
    ulong serial=f.app.window_lifecycle.keys.intercept_serial;f.app.window_lifecycle.keys.intercept_serial=ulong::max;uint calls=trace.calls;
    check(@fault_is(consumer::dispatch(f,&map,consumer::down(input::Key.F8),6,&body),gpui::GENERATION_EXHAUSTED) && trace.calls==calls,"Interceptor serial exhaustion rejects before callbacks");f.app.window_lifecycle.keys.intercept_serial=serial;
    f.close();mem::free(f);
}
fn void run(){app_owned_without_entity();order_stop_and_reports();registration_retirement_and_ownership();modifiers_faults_and_reentry();io::printn("Registered App keystroke interception checks passed");}
