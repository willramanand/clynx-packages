module app_action_checks;
import gpui @public,gpui::app_action,gpui::app_action_capture,gpui::app_action_values,app_action_scope_checks;
import gpui::app_keystroke_observation,app_keystroke_checks @public;
import desktop_key_checks @public;
import ui,ui::windows @public,input,input::bindings,key_consumer_checks @public,window_observation_checks @public,tree_chord_checks,std::io,libc;
alias windows=module ui::windows;alias consumer=module key_consumer_checks;alias fakes=module window_observation_checks;
enum Mode {ACCEPT,PROPAGATE,CANCEL,REGISTER,CANCEL_OLDER,REPLACE_OLDER,FAIL,REENTER,RETIRE}
struct Trace {uint calls,drops,clones,owners;uint[64] tags;bool registered;fakes::Fixture* fixture;input::bindings::Keymap* map;}
struct Payload {Trace* trace;uint tag;Mode mode;}
struct Owned {Trace* trace;bool live;}
alias Capture=app_action_capture::View{Payload};
Capture escaped;app_action_values::View escaped_event;gpui::AppActionControl escaped_control;
gpui::Subscription current,late,older;excuse {EXPECTED_APP_ACTION_FAULT}
fn void check(bool value,String message){if(!value){io::eprintfn("APP ACTION FAILED: %s",message);libc::exit(1);}}
macro bool @fault_is(#expression,fault expected){if(catch error=#expression)return error==expected;return false;}
fn void Owned.dispose(&self){if(self.live){self.trace.drops++;self.trace.owners--;*self={};}}
fn Owned? Owned.clone(self){self.trace.clones++;self.trace.owners++;return self;}
fn void? callback(Capture capture,app_action_values::View event,gpui::AppActionControl control,gpui::App* app)
{
    Payload payload=capture.read()!;Trace* trace=payload.trace;trace.tags[trace.calls++]=payload.tag;
    check(event.action()! != (ui::Action)0,"Global callback sees current candidate identity");
    if(escaped_control.observer.app && escaped_control.observer.slot!=control.observer.slot)
    {check(@fault_is(escaped_control.propagate(),gpui::STALE_APP_ACTION) || @fault_is(escaped_control.propagate(),gpui::STALE_SUBSCRIPTION),"Control from preceding handler cannot alter current handler");}
    escaped=capture;escaped_event=event;escaped_control=control;
    check(@fault_is(app.flush(),gpui::APP_ACTION_BUSY),"Global callback retains active Window scope");
    capture.set(payload)!;
    switch(payload.mode)
    {
        case Mode.PROPAGATE:control.propagate()!;
        case Mode.CANCEL:current.cancel()!;(void)capture.read()!;(void)event.action()!;control.propagate()!;
        case Mode.CANCEL_OLDER:older.cancel()!;control.propagate()!;
        case Mode.REPLACE_OLDER:
            older.cancel()!;late=app_action::on_action{Payload}(app,event.action()!,{trace,99,Mode.ACCEPT},&callback)!;control.propagate()!;
        case Mode.REGISTER:
            if(!trace.registered){trace.registered=true;late=app_action::on_action{Payload}(app,event.action()!,{trace,99,Mode.ACCEPT},&callback)!;}
            control.propagate()!;
        case Mode.FAIL:return EXPECTED_APP_ACTION_FAULT~;
        case Mode.REENTER:
            windows::AnyWindowHandle saved=trace.fixture.a;trace.fixture.a=trace.fixture.b;defer trace.fixture.a=saved;consumer::Trace body;
            check(@fault_is(consumer::dispatch(trace.fixture,trace.map,consumer::down(input::Key.F8),50,&body),gpui::APP_ACTION_BUSY) && !body.intercepts,"Cross-window nested consumer rejects before input callbacks");
        case Mode.RETIRE:event.window()!.remove_window()!;
        default:
    }
}
fn void? owned_callback(app_action_capture::View{Owned} capture,app_action_values::View event,gpui::AppActionControl control,gpui::App* app)
{Owned value=capture.clone_owned()!;value.trace.calls++;value.dispose();(void)event.action()!;}
fn gpui::Subscription watch(fakes::Fixture* f,Trace* trace,uint tag,Mode mode,ui::Action action=(ui::Action)99)
{return app_action::on_action{Payload}(&f.app,action,{trace,tag,mode},&callback)!!;}
fn void order_completion_and_elements()
{
    fakes::Fixture* f=consumer::fixture();Trace* trace=mem::new(Trace);defer mem::free(trace);input::bindings::Keymap map;consumer::Trace body;
    app_keystroke_checks::Trace* reports=mem::new(app_keystroke_checks::Trace);defer mem::free(reports);
    gpui::Subscription report=app_keystroke_observation::observe{app_keystroke_checks::Payload}(&f.app,{reports,1},&app_keystroke_checks::reported)!!;
    (void)map.bind({input::Key.F8,(input::Modifiers)0},(ui::Action)99)!!;
    older=watch(f,trace,1,Mode.ACCEPT);current=watch(f,trace,2,Mode.PROPAGATE);gpui::Subscription unrelated=watch(f,trace,7,Mode.ACCEPT,(ui::Action)98);
    windows::KeyDispatchResult result=consumer::dispatch(f,&map,consumer::down(input::Key.F8),0,&body)!!;
    check(trace.calls==2 && trace.tags[0]==2 && trace.tags[1]==1 && result.consumed && result.commands==1 && !result.raw_steps && !body.actions && !body.raw,"Newest global propagates to older accepting handler with exactly one real completion and no raw step");
    check(f.app.flush()!!==1 && reports.calls==1 && reports.snapshot.info.action==(ui::Action)99,"Global acceptance publishes one completed keystroke report");
    check(@fault_is(escaped.read(),gpui::STALE_APP_ACTION) && @fault_is(escaped_event.action(),gpui::STALE_APP_ACTION) && @fault_is(escaped_control.propagate(),gpui::STALE_APP_ACTION),"Capture event and propagation aliases expire after callback");
    gpui::Subscription element=watch(f,trace,3,Mode.ACCEPT,(ui::Action)1);uint calls=trace.calls;
    (void)map.bind({input::Key.F5,(input::Modifiers)0},(ui::Action)1)!!;
    result=consumer::dispatch(f,&map,consumer::down(input::Key.F5),1,&body)!!;
    check(result.commands==1 && trace.calls==calls,"Accepting Element bubble suppresses App handlers");
    result=consumer::dispatch(f,&map,consumer::down(input::Key.F5),2,&body,consumer::Mode.PROPAGATE)!!;
    check(result.commands==1 && trace.calls==calls+1 && trace.tags[trace.calls-1]==3,"Propagating Element route reaches App bubble");
    current.cancel()!!;older.cancel()!!;current=watch(f,trace,4,Mode.PROPAGATE);
    result=consumer::dispatch(f,&map,consumer::down(input::Key.F8),3,&body)!!;
    check(!result.consumed && !result.commands && result.raw_steps==1,"All global handlers propagating reaches original raw fallback");
    f.close();mem::free(f);escaped_control={};
}
fn void candidates_mutation_and_faults()
{
    fakes::Fixture* f=consumer::fixture();Trace* trace=mem::new(Trace);defer mem::free(trace);input::bindings::Keymap map;consumer::Trace body;
    (void)map.bind({input::Key.F8,(input::Modifiers)0},(ui::Action)99)!!;
    current=watch(f,trace,1,Mode.REGISTER);
    windows::KeyDispatchResult result=consumer::dispatch(f,&map,consumer::down(input::Key.F8),0,&body)!!;
    check(trace.calls==1 && !result.commands && result.raw_steps==1,"Registration during callback waits for next dispatch snapshot");
    result=consumer::dispatch(f,&map,consumer::down(input::Key.F8),1,&body)!!;
    check(trace.calls==2 && trace.tags[1]==99 && result.commands==1,"Late registration is newest handler on next dispatch");late.cancel()!!;current.cancel()!!;
    older=watch(f,trace,2,Mode.ACCEPT);current=watch(f,trace,3,Mode.CANCEL_OLDER);
    result=consumer::dispatch(f,&map,consumer::down(input::Key.F8),2,&body)!!;
    check(trace.calls==3 && !result.commands,"Cancellation skips an older snapshotted handler");current.cancel()!!;
    older=watch(f,trace,10,Mode.ACCEPT);current=watch(f,trace,11,Mode.REPLACE_OLDER);uint prior=trace.calls;
    result=consumer::dispatch(f,&map,consumer::down(input::Key.F8),2,&body)!!;
    check(trace.calls==prior+1 && !result.commands,"Cancelled slot reused by a new registration does not enter captured generation order");late.cancel()!!;current.cancel()!!;
    current=watch(f,trace,4,Mode.CANCEL);result=consumer::dispatch(f,&map,consumer::down(input::Key.F8),3,&body)!!;
    check(!current.app && !result.commands && @fault_is(escaped.read(),gpui::STALE_APP_ACTION),"Self cancellation keeps capture valid through return then disposes it");
    current=watch(f,trace,5,Mode.FAIL);
    check(@fault_is(consumer::dispatch(f,&map,consumer::down(input::Key.F8),4,&body),EXPECTED_APP_ACTION_FAULT) && !f.app.action_state.frame && !windows::access(f.a)!!.key_dispatch && !current.status()!!.running,"Callback fault unwinds frame running flag and key consumer");current.cancel()!!;
    trace.fixture=f;trace.map=&map;tree_chord_checks::build(&windows::access(f.b)!!.tree);current=watch(f,trace,6,Mode.REENTER);
    result=consumer::dispatch(f,&map,consumer::down(input::Key.F8),5,&body)!!;check(result.commands==1,"Rejected nested consumer leaves outer acceptance usable");current.cancel()!!;
    current=watch(f,trace,12,Mode.ACCEPT);ulong serial=f.app.action_state.serial;f.app.action_state.serial=ulong::max;
    check(@fault_is(consumer::dispatch(f,&map,consumer::down(input::Key.F8),5,&body),gpui::GENERATION_EXHAUSTED) && !f.app.action_state.frame && !current.status()!!.running,"Global action serial exhaustion rejects without exposing callback scopes");
    f.app.action_state.serial=serial;current.cancel()!!;
    input::bindings::NamedKeymap* named=mem::new(input::bindings::NamedKeymap);defer mem::free(named);input::bindings::Stroke[1] stroke={{input::Key.F8,(input::Modifiers)0}};
    (void)named.add_binding(stroke[..],{.action=(ui::Action)98})!!;(void)named.add_binding(stroke[..],{.action=(ui::Action)99})!!;
    older=watch(f,trace,7,Mode.ACCEPT,(ui::Action)98);current=watch(f,trace,8,Mode.PROPAGATE);
    uint count=trace.calls;result=consumer::dispatch_named(f,named,consumer::down(input::Key.F8),6,&body)!!;
    check(trace.calls==count+2 && trace.tags[count]==8 && trace.tags[count+1]==7 && result.commands==1 && !result.raw_steps,"Propagating global candidate advances to next matching global action");
    current.cancel()!!;older.cancel()!!;current=watch(f,trace,9,Mode.RETIRE);
    result=consumer::dispatch(f,&map,consumer::down(input::Key.F8),7,&body)!!;
    check(result.retired && result.consumed && result.commands==1 && !result.raw_steps,"Retiring accepting global completes once before consumer exit");
    f.close();mem::free(f);escaped_control={};
}
fn void ownership()
{
    gpui::App* app=mem::new(gpui::App);app.init()!!;Trace* trace=mem::new(Trace);defer mem::free(trace);trace.owners=1;Owned value={trace,true};
    check(@fault_is(app_action::adopt{Owned}(app,(ui::Action)0,&value,&owned_callback),gpui::INVALID_CALLBACK) && value.live,"Rejected adoption preserves owned source");
    gpui::Subscription token=app_action::adopt{Owned}(app,(ui::Action)99,&value,&owned_callback)!!;
    check(!value.live && !app.live_entities && !app.live_stores,"App capture needs no entity or registration Window");
    check(!app.dispatch_global_action((ui::Action)99)!! && trace.calls==1 && trace.clones==1 && trace.drops==1 && trace.owners==1 && !app.window_lifecycle,"App-only callback can explicitly clone its owned capture without key report allocation");
    app.close()!!;mem::free(app);
    check(trace.drops==2 && !trace.owners,"App close releases adopted action capture exactly once after callback clone disposal");
    fakes::Fixture* f=consumer::fixture();input::bindings::Keymap map;consumer::Trace body;(void)map.bind({input::Key.F8,(input::Modifiers)0},(ui::Action)99)!!;
    value={trace,true};trace.owners=1;token=app_action::clone{Owned}(&f.app,(ui::Action)99,value,&owned_callback)!!;
    windows::KeyDispatchResult result=consumer::dispatch(f,&map,consumer::down(input::Key.F8),0,&body)!!;token.cancel()!!;value.dispose();
    check(result.commands==1 && trace.clones==3 && trace.drops==5 && !trace.owners,"Explicit registration and scoped capture clones balance all owned drops");f.close();mem::free(f);
}
fn void host_completion()
{
    desktop_key_checks::Fixture* f=mem::new(desktop_key_checks::Fixture);defer mem::free(f);f.init();
    Trace* trace=mem::new(Trace);defer mem::free(trace);input::bindings::Keymap map;
    (void)map.bind({input::Key.F8,(input::Modifiers)0},(ui::Action)99)!!;
    gpui::Subscription first=app_action::on_action{Payload}(&f.app,(ui::Action)99,{trace,1,Mode.ACCEPT},&callback)!!;
    gpui::Subscription second=app_action::on_action{Payload}(&f.app,(ui::Action)99,{trace,2,Mode.PROPAGATE},&callback)!!;
    app_keystroke_checks::Trace* reports=mem::new(app_keystroke_checks::Trace);defer mem::free(reports);
    gpui::Subscription report=app_keystroke_observation::observe{app_keystroke_checks::Payload}(&f.app,{reports,1},&app_keystroke_checks::reported)!!;
    f.input(input::Key.F8);windows::KeyDispatchResult result=desktop_key_checks::dispatch(f,&map)!!;
    check(result.consumed && result.commands==1 && !result.raw_steps && !f.trace.actions && f.trace.native.keys==1 && f.trace.consumed && trace.calls==2,"Host wrapper acknowledges global-only F8 acceptance consumed exactly once");
    check(f.app.flush()!!==1 && reports.calls==1 && reports.snapshot.info.action==(ui::Action)99,"Host global completion reports exactly once through actual deferred path");
    first.cancel()!!;second.cancel()!!;current=app_action::on_action{Payload}(&f.app,(ui::Action)99,{trace,3,Mode.FAIL},&callback)!!;
    f.input(input::Key.F8);uint attempts=f.trace.attempts;
    check(@fault_is(desktop_key_checks::dispatch(f,&map),EXPECTED_APP_ACTION_FAULT) && f.trace.attempts==attempts+1 && f.trace.consumed && !f.host.state.busy && !windows::access(f.window)!!.key_dispatch,"Faulting global handler unwinds Host consumer and conservatively completes original native ticket once");
    f.close();escaped_control={};
}
fn void run()
{
    check(gpui::App::size<=65536,"Bounded App remains suitable for ordinary caller locals");
    app_action_scope_checks::run();ownership();order_completion_and_elements();candidates_mutation_and_faults();host_completion();io::printn("App global action checks passed.");
}
