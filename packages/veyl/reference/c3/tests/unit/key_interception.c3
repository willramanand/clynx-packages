module key_interception_checks;
import gpui @public,gpui::keystroke_interception,gpui::key_intercept_capture,gpui::key_intercept_values;
import gpui::app_keystroke_observation,app_keystroke_checks @public;
import gpui::entity,ui::window::keys,ui::elements @public,input::listeners,input::listeners::capture,input::context;
import platform,text;
import ui,ui::windows @public,input,input::bindings,key_consumer_checks @public,window_observation_checks @public,tree_chord_checks,std::io,libc;
alias consumer=module key_consumer_checks;alias fakes=module window_observation_checks;alias windows=module ui::windows;
enum Mode {PASS,STOP,PROPAGATE,FAIL,CANCEL,RETIRE,REGISTER,REENTER,FOCUS}
struct Trace {uint calls,drops,clones,owners;uint[128] tags;bool registered,retired;windows::KeystrokeInfo info;fakes::Fixture* fixture;input::bindings::Keymap* map;ui::elements::ElementId focus_target;}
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
        case Mode.FOCUS:windows::context_data(window)!.tree.focus(trace.focus_target)!;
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
    check(trace.calls==2 && trace.tags[0]==1 && trace.tags[1]==2 && result.consumed && !result.commands && result.raw_steps==1 && !body.intercepts && !f.app.flush()!! && !reports.calls,"All registered callbacks observe in order after a stop, then bindings/lexical stages and post reports stay suppressed without raw restoration");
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
fn void v255_captured_focus_route()
{
    fakes::Fixture* f=consumer::fixture();Trace* trace=mem::new(Trace);defer mem::free(trace);
    input::listeners::Registry registry;registry.init(&f.app)!!;
    consumer::RawPayload a_payload={1};consumer::RawPayload b_payload={100};
    input::listeners::Listener a_listener=capture::adopt{fakes::TargetState,consumer::RawPayload}(&registry,input::listeners::key_down(),f.target.downgrade()!!,&a_payload,&consumer::same_model_raw)!!;
    input::listeners::Listener b_listener=capture::adopt{fakes::TargetState,consumer::RawPayload}(&registry,input::listeners::key_down(),f.target.downgrade()!!,&b_payload,&consumer::same_model_raw)!!;
    a_payload={10};b_payload={1000};
    input::listeners::Listener a_up=capture::adopt{fakes::TargetState,consumer::RawPayload}(&registry,input::listeners::key_up(),f.target.downgrade()!!,&a_payload,&consumer::same_model_raw)!!;
    input::listeners::Listener b_up=capture::adopt{fakes::TargetState,consumer::RawPayload}(&registry,input::listeners::key_up(),f.target.downgrade()!!,&b_payload,&consumer::same_model_raw)!!;
    ui::elements::Tree* tree=&windows::access(f.a)!!.tree;
    input::context::KeyContext a_context=input::context::parse_context("OriginA")!!;
    input::context::KeyContext b_context=input::context::parse_context("OriginB")!!;
    tree.@frame({0,0,100,70},ui::elements::box((ui::elements::Key)1,0).column(0,0);ui::elements::Frame frame)
    {
        ui::elements::Node a_node=frame.add(frame.root()!!,ui::elements::box((ui::elements::Key)2,30).on_click((ui::Action)1).on_action((ui::Action)1).key_context((input::bindings::Context)1).listen(a_listener)!!.listen(a_up)!!)!!;
        ui::elements::Node b_node=frame.add(frame.root()!!,ui::elements::box((ui::elements::Key)3,30).on_click((ui::Action)2).on_action((ui::Action)2).key_context((input::bindings::Context)2).listen(b_listener)!!.listen(b_up)!!)!!;
        frame.named_context(a_node,&a_context)!!;frame.named_context(b_node,&b_context)!!;
        frame.finish()!!;
    }!!;a_listener.dispose();b_listener.dispose();a_up.dispose();b_up.dispose();
    ui::elements::ElementId origin=tree_chord_checks::target(tree,(ui::elements::Key)2);trace.focus_target=tree_chord_checks::target(tree,(ui::elements::Key)3);
    current=watch(f,trace,1,Mode.FOCUS);input::bindings::Keymap map;
    (void)map.bind({input::Key.F5,input::CONTROL},(ui::Action)1,(input::bindings::Context)1)!!;
    (void)map.bind({input::Key.F5,input::CONTROL},(ui::Action)2,(input::bindings::Context)2)!!;
    tree.focus(origin)!!;consumer::Trace body;
    windows::KeyDispatchResult result=consumer::dispatch(f,&map,consumer::down(input::Key.F5,input::CONTROL),0,&body)!!;
    check(result.commands==1 && body.seen[0]==(ui::Action)1 && tree.focused()!!.equals(trace.focus_target),"V255 binding uses pre-interceptor context/path while actual focus remains changed");
    tree.focus(origin)!!;uint prior=f.target.read(&f.app)!!.last;
    result=consumer::dispatch(f,&map,consumer::down(input::Key.F8),1,&body)!!;
    check(result.raw_steps==1 && f.target.read(&f.app)!!.last==prior+1,"V255 raw key listeners follow captured path instead of interceptor-selected sibling");
    input::bindings::NamedKeymap* named=mem::new(input::bindings::NamedKeymap);defer mem::free(named);
    (void)named.bind_when({input::Key.F5,input::CONTROL},(ui::Action)1,"OriginA")!!;
    (void)named.bind_when({input::Key.F5,input::CONTROL},(ui::Action)2,"OriginB")!!;
    tree.focus(origin)!!;body={};result=consumer::dispatch_named(f,named,consumer::down(input::Key.F5,input::CONTROL),2,&body)!!;
    check(result.commands==1 && body.seen[0]==(ui::Action)1,"V255 conditional-map resolution and route validation use captured origin");
    app_keystroke_checks::Trace* reports=mem::new(app_keystroke_checks::Trace);defer mem::free(reports);
    gpui::Subscription observer=app_keystroke_observation::observe{app_keystroke_checks::Payload}(&f.app,{reports,1},&app_keystroke_checks::reported)!!;
    tree.focus(origin)!!;body={};(void)consumer::dispatch(f,&map,consumer::down(input::Key.F5,input::CONTROL),3,&body)!!;(void)f.app.flush()!!;
    check(reports.snapshot.contexts.count==1 && reports.snapshot.contexts.storage[0].numeric==(input::bindings::Context)1 && reports.snapshot.info.action==(ui::Action)1,"V255 completion report retains original path contexts after focus changes");
    observer.cancel()!!;trace.focus_target={};tree.focus(origin)!!;prior=f.target.read(&f.app)!!.last;
    result=consumer::dispatch(f,&map,consumer::down(input::Key.F8),4,&body)!!;
    check(!tree.focused()!!.slot && f.target.read(&f.app)!!.last==prior+1,"V255 clearing focus preserves captured raw routing without restoring focus");
    current.cancel()!!;tree.focus(origin)!!;uint actions;
    result=keys::@dispatch{fakes::TargetState}(f.a,f.target,&map,consumer::down(input::Key.F5,input::CONTROL),5;windows::KeyStep step,windows::KeyControl control,entity::Context{fakes::TargetState} model,windows::Context window)
    {
        if(step.phase==windows::KeyPhase.INTERCEPT)windows::context_data(window)!!.tree.focus(tree_chord_checks::target(tree,(ui::elements::Key)3))!!;
        if(step.phase==windows::KeyPhase.ACTION){check(step.action.handler.equals(origin),"V255 lexical interceptor retains original action-handler path");actions++;}
    }!!;
    check(result.commands==1 && actions==1,"V255 lexical interception uses same captured route as registered interception");
    tree.focus(origin)!!;map={};input::bindings::Stroke[2] sequence={{input::Key.TAB,(input::Modifiers)0},{input::Key.F5,(input::Modifiers)0}};
    (void)map.bind_sequence(sequence[..],(ui::Action)1,(input::bindings::Context)1)!!;
    (void)map.bind({input::Key.F6,input::CONTROL},(ui::Action)1,(input::bindings::Context)1)!!;
    (void)map.bind({input::Key.F6,input::CONTROL},(ui::Action)2,(input::bindings::Context)2)!!;
    (void)consumer::dispatch(f,&map,consumer::down(input::Key.TAB),6,&body)!!;
    (void)consumer::dispatch(f,&map,{.kind=input::Kind.KEY_UP,.key=input::Key.TAB},7,&body)!!;
    prior=f.target.read(&f.app)!!.last;body={};
    result=keys::@dispatch{fakes::TargetState}(f.a,f.target,&map,consumer::down(input::Key.F6,input::CONTROL),8;windows::KeyStep step,windows::KeyControl control,entity::Context{fakes::TargetState} model,windows::Context window)
    {
        if(step.phase==windows::KeyPhase.ACTION){check(step.action.handler.equals(origin),"V255 fresh binding retains captured path across replay focus change");}
    }!!;
    check(result.commands==1 && f.target.read(&f.app)!!.last==prior+11 && tree.focused()!!.equals(tree_chord_checks::target(tree,(ui::elements::Key)3)),"V255 replay group captures one raw route before Tab changes focus, then fresh binding keeps arrival path");
    f.a.remove()!!;registry.close()!!;f.close();mem::free(f);
}
fn void v255_current_input_preference()
{
    fakes::Fixture* f=consumer::fixture();Trace* trace=mem::new(Trace);defer mem::free(trace);
    ui::elements::Tree* tree=&windows::access(f.a)!!.tree;
    text::Font font=platform::capabilities().shaped_text?(text::Font){}:text::font("GPUI-C3-MetricsProbe")!!;
    tree.@frame({0,0,100,70},ui::elements::box((ui::elements::Key)1,0).column(0,0);ui::elements::Frame frame)
    {
        (void)frame.add(frame.root()!!,ui::elements::box((ui::elements::Key)2,30).text_field((ui::Action)8,"A",16,{0,0},ui::rgb(0xffffff)).font(font).key_context((input::bindings::Context)1).on_action((ui::Action)1))!!;
        (void)frame.add(frame.root()!!,ui::elements::box((ui::elements::Key)3,30).on_click((ui::Action)2).key_context((input::bindings::Context)2).on_action((ui::Action)2))!!;
        frame.finish()!!;
    }!!;
    ui::elements::ElementId field=tree_chord_checks::target(tree,(ui::elements::Key)2);
    ui::elements::ElementId button=tree_chord_checks::target(tree,(ui::elements::Key)3);
    input::bindings::Keymap map;(void)map.bind({input::Key.F5,input::CONTROL},(ui::Action)1,(input::bindings::Context)1)!!;
    (void)map.bind({input::Key.F5,input::CONTROL},(ui::Action)2,(input::bindings::Context)2)!!;
    input::Event event=consumer::down(input::Key.F5,input::CONTROL);event.key_text=input::key_text(input::KeyTextMode.PREFER_CHARACTER,"x")!!;event.key_ticket={1,1};
    trace.focus_target=button;current=watch(f,trace,1,Mode.FOCUS);tree.focus(field)!!;consumer::Trace body;
    windows::KeyDispatchResult result=consumer::dispatch(f,&map,event,0,&body)!!;
    check(trace.info.preference==windows::InputPreference.CHARACTER_INPUT && result.commands==1 && body.seen[0]==(ui::Action)1 && tree.focused()!!.equals(button),"V255 reevaluated noneditable preference permits original-path binding");
    trace.focus_target=field;body={};tree.focus(button)!!;
    result=consumer::dispatch(f,&map,event,1,&body)!!;
    check(trace.info.preference==windows::InputPreference.KEY_BINDINGS && !result.commands && result.raw_steps==1 && tree.focused()!!.equals(field),"V255 reevaluated editable preference suppresses original-path binding without restoring focus");
    current.cancel()!!;f.close();mem::free(f);
}
fn void v257_modifier_consumer()
{
    fakes::Fixture* f=consumer::fixture();input::listeners::Registry registry;registry.init(&f.app)!!;
    consumer::ModifierPayload payload={.delta=1};input::listeners::Listener root=capture::adopt{fakes::TargetState,consumer::ModifierPayload}(&registry,input::listeners::modifiers_changed(),f.target.downgrade()!!,&payload,&consumer::modifier_raw)!!;
    payload={.delta=10};input::listeners::Listener first=capture::adopt{fakes::TargetState,consumer::ModifierPayload}(&registry,input::listeners::modifiers_changed(),f.target.downgrade()!!,&payload,&consumer::modifier_raw)!!;
    payload={.delta=100};input::listeners::Listener second=capture::adopt{fakes::TargetState,consumer::ModifierPayload}(&registry,input::listeners::modifiers_changed(),f.target.downgrade()!!,&payload,&consumer::modifier_raw)!!;
    ui::elements::Tree* tree=&windows::access(f.a)!!.tree;
    tree.@frame({0,0,100,70},ui::elements::box((ui::elements::Key)1,0).column(0,0).on_action((ui::Action)1).listen(root)!!;ui::elements::Frame frame)
    {
        (void)frame.add(frame.root()!!,ui::elements::box((ui::elements::Key)2,30).on_click((ui::Action)1).listen(first)!!)!!;
        (void)frame.add(frame.root()!!,ui::elements::box((ui::elements::Key)3,30).on_click((ui::Action)2).listen(second)!!)!!;frame.finish()!!;
    }!!;root.dispose();first.dispose();second.dispose();
    tree.focus(tree_chord_checks::target(tree,(ui::elements::Key)2))!!;consumer::Trace body;input::bindings::Keymap map;
    windows::KeyDispatchResult result=consumer::dispatch(f,&map,{.kind=input::Kind.MODIFIERS_SYNC},0,&body)!!;
    check(result.raw_steps==1 && !body.intercepts && f.target.read(&f.app)!!.notifications==2 && f.target.read(&f.app)!!.last==11,"V257 synchronization reaches modifier listeners without keystroke interception");
    (void)map.bind({input::Key.MODIFIER_SHIFT,(input::Modifiers)0},(ui::Action)1)!!;
    (void)consumer::dispatch(f,&map,{.kind=input::Kind.MODIFIERS_CHANGED,.modifiers=input::SHIFT},1,&body)!!;uint before=f.target.read(&f.app)!!.notifications;
    result=consumer::dispatch(f,&map,{.kind=input::Kind.MODIFIERS_CHANGED},2,&body)!!;
    check(result.commands==1 && !result.raw_steps && f.target.read(&f.app)!!.notifications==before,"V257 accepted clean-release binding suppresses later modifier notifications");
    map={};Trace* trace=mem::new(Trace);defer mem::free(trace);trace.focus_target=tree_chord_checks::target(tree,(ui::elements::Key)3);current=watch(f,trace,1,Mode.FOCUS);
    (void)consumer::dispatch(f,&map,{.kind=input::Kind.MODIFIERS_CHANGED,.modifiers=input::SHIFT},3,&body)!!;uint prior=f.target.read(&f.app)!!.last;
    result=consumer::dispatch(f,&map,{.kind=input::Kind.MODIFIERS_CHANGED},4,&body)!!;
    check(trace.calls==1 && result.raw_steps==1 && f.target.read(&f.app)!!.last==prior+11 && tree.focused()!!.equals(trace.focus_target),"V257 unbound clean release uses pre-interceptor modifier path without reverting focus");
    current.cancel()!!;payload={.delta=10,.stop=true};first=capture::adopt{fakes::TargetState,consumer::ModifierPayload}(&registry,input::listeners::modifiers_changed(),f.target.downgrade()!!,&payload,&consumer::modifier_raw)!!;
    tree.@frame({0,0,100,70},ui::elements::box((ui::elements::Key)1,0).column(0,0);ui::elements::Frame frame)
    {(void)frame.add(frame.root()!!,ui::elements::box((ui::elements::Key)2,30).on_click((ui::Action)1).listen(first)!!)!!;frame.finish()!!;}!!;first.dispose();tree.focus(tree_chord_checks::target(tree,(ui::elements::Key)2))!!;
    app_keystroke_checks::Trace* reports=mem::new(app_keystroke_checks::Trace);defer mem::free(reports);
    gpui::Subscription observer=app_keystroke_observation::observe{app_keystroke_checks::Payload}(&f.app,{reports,1},&app_keystroke_checks::reported)!!;
    (void)consumer::dispatch(f,&map,{.kind=input::Kind.MODIFIERS_CHANGED,.modifiers=input::SHIFT},5,&body)!!;
    result=consumer::dispatch(f,&map,{.kind=input::Kind.MODIFIERS_CHANGED},6,&body)!!;
    check(result.consumed && result.raw_steps==1 && !f.app.flush()!! && !reports.calls,"V257 raw modifier stop consumes input and suppresses completed-keystroke report");
    observer.cancel()!!;f.a.remove()!!;registry.close()!!;f.close();mem::free(f);
}
struct StoppedPayload {uint delta;bool restore,fail;}
fn void? stopped_raw(capture::View{fakes::TargetState,StoppedPayload} capture,entity::Context{fakes::TargetState} model,input::listeners::Control control,input::listeners::Event event)
{
    StoppedPayload payload=capture.read()!;fakes::TargetState value=model.read()!;value.last+=payload.delta;model.set(value)!;
    if(payload.restore)control.propagate()!;
    if(payload.fail)return EXPECTED_INTERCEPT_FAULT~;
}
fn input::listeners::Listener stopped_listener(input::listeners::Registry* registry,fakes::Fixture* f,input::listeners::Spec spec,uint delta,bool restore=false,bool fail=false)
{
    StoppedPayload payload={delta,restore,fail};
    return capture::adopt{fakes::TargetState,StoppedPayload}(registry,spec,f.target.downgrade()!!,&payload,&stopped_raw)!!;
}
fn void stopped_frame(fakes::Fixture* f,input::listeners::Listener[] root_listeners,input::listeners::Listener[] child_listeners={})
{
    ui::elements::Tree* tree=&windows::access(f.a)!!.tree;
    ui::elements::Element root=ui::elements::box((ui::elements::Key)1,0).column(0,0).on_action((ui::Action)1);
    ui::elements::Element child=ui::elements::box((ui::elements::Key)2,30).on_click((ui::Action)1);
    foreach(listener:root_listeners)root=root.listen(listener)!!;
    foreach(listener:child_listeners)child=child.listen(listener)!!;
    tree.@frame({0,0,100,70},root;ui::elements::Frame frame)
    {(void)frame.add(frame.root()!!,child)!!;frame.finish()!!;}!!;
    tree.focus(tree_chord_checks::target(tree,(ui::elements::Key)2))!!;
}
fn void v261_stopped_capture()
{
    fakes::Fixture* f=consumer::fixture();Trace* trace=mem::new(Trace);defer mem::free(trace);
    input::listeners::Registry registry;registry.init(&f.app)!!;
    input::listeners::Listener capture_down=stopped_listener(&registry,f,input::listeners::key_down(input::listeners::Phase.CAPTURE),10,true);
    input::listeners::Listener bubble_down=stopped_listener(&registry,f,input::listeners::key_down(),1);
    input::listeners::Listener up=stopped_listener(&registry,f,input::listeners::key_up(),100);
    input::listeners::Listener click_listener=stopped_listener(&registry,f,input::listeners::click(),1000);
    input::listeners::Listener faulty=stopped_listener(&registry,f,input::listeners::key_down(input::listeners::Phase.CAPTURE),10000,true,true);
    consumer::ModifierPayload modifier_payload={.delta=100000};
    input::listeners::Listener modifier=capture::adopt{fakes::TargetState,consumer::ModifierPayload}(&registry,input::listeners::modifiers_changed(),f.target.downgrade()!!,&modifier_payload,&consumer::modifier_raw)!!;
    input::listeners::Listener[1] root={capture_down};input::listeners::Listener[1] child={bubble_down};stopped_frame(f,root[..],child[..]);
    input::bindings::Keymap map;(void)map.bind({input::Key.F5,input::CONTROL},(ui::Action)1)!!;
    app_keystroke_checks::Trace* reports=mem::new(app_keystroke_checks::Trace);defer mem::free(reports);
    gpui::Subscription observer=app_keystroke_observation::observe{app_keystroke_checks::Payload}(&f.app,{reports,1},&app_keystroke_checks::reported)!!;
    current=watch(f,trace,1,Mode.STOP);consumer::Trace body;uint before=f.target.read(&f.app)!!.last;
    windows::KeyDispatchResult result=consumer::dispatch(f,&map,consumer::down(input::Key.F5,input::CONTROL),0,&body)!!;
    check(result.raw_steps==1 && !result.commands && !result.consumed && !body.intercepts && body.raw==1 && f.target.read(&f.app)!!.last==before+11,"V261 stopped registered interceptor enters capture; capture can restore raw/default path without resolving binding");
    check(f.app.flush()!!==1 && reports.calls==1 && !reports.snapshot.info.action,"V261 restored raw completion publishes actual keystroke with no accepted binding");
    result=consumer::dispatch(f,&map,consumer::down(input::Key.SPACE),0,&body)!!;
    check(result.consumed && !result.commands,"V261 restored capture can execute actual Space default arming");(void)f.app.flush()!!;
    result=consumer::dispatch(f,&map,{.kind=input::Kind.KEY_UP,.key=input::Key.SPACE},0,&body)!!;
    check(result.consumed && result.commands==1,"V261 release completes actual default armed after stopped interception");
    current.cancel()!!;before=f.target.read(&f.app)!!.last;body={};
    result=consumer::dispatch(f,&map,consumer::down(input::Key.F5,input::CONTROL),1,&body,consumer::Mode.STOP_INTERCEPT)!!;
    check(!result.consumed && !result.commands && body.intercepts==1 && body.raw==1 && f.target.read(&f.app)!!.last==before+11,"V261 lexical stop follows same captured raw restoration policy");(void)f.app.flush()!!;
    current=watch(f,trace,1,Mode.STOP);
    input::listeners::Listener[2] ordered={bubble_down,capture_down};stopped_frame(f,ordered[..]);before=f.target.read(&f.app)!!.last;body={};uint reports_before=reports.calls;
    result=consumer::dispatch(f,&map,consumer::down(input::Key.F5,input::CONTROL),2,&body)!!;
    check(result.consumed && result.raw_steps==1 && !body.raw && f.target.read(&f.app)!!.last==before && !f.app.flush()!! && reports.calls==reports_before,"V261 first bubble-only wrapper consumes stopped capture before later capture callback");
    ordered={up,capture_down};stopped_frame(f,ordered[..]);before=f.target.read(&f.app)!!.last;body={};
    result=consumer::dispatch(f,&map,consumer::down(input::Key.F5,input::CONTROL),3,&body)!!;
    check(!result.consumed && f.target.read(&f.app)!!.last==before+10,"V261 source paints down wrappers before up wrappers regardless of fluent declaration order");(void)f.app.flush()!!;
    root[0]=modifier;child[0]=capture_down;stopped_frame(f,root[..],child[..]);before=f.target.read(&f.app)!!.last;body={};
    result=consumer::dispatch(f,&map,consumer::down(input::Key.F5,input::CONTROL),3,&body)!!;
    check(!result.consumed && f.target.read(&f.app)!!.last==before+10,"V261 nodes without key wrappers do not prevent descendant capture from restoring propagation");(void)f.app.flush()!!;
    root[0]=up;stopped_frame(f,root[..],child[..]);before=f.target.read(&f.app)!!.last;body={};
    result=consumer::dispatch(f,&map,consumer::down(input::Key.F5,input::CONTROL),3,&body)!!;
    check(result.consumed && f.target.read(&f.app)!!.last==before,"V261 wrong event type in first painted wrapper preserves stop before descendant capture");
    root[0]=modifier;stopped_frame(f,root[..]);
    (void)consumer::dispatch(f,&map,{.kind=input::Kind.MODIFIERS_CHANGED,.modifiers=input::SHIFT},3,&body)!!;before=f.target.read(&f.app)!!.last;reports_before=reports.calls;
    result=consumer::dispatch(f,&map,{.kind=input::Kind.MODIFIERS_CHANGED},3,&body)!!;
    check(result.consumed && !result.commands && f.target.read(&f.app)!!.last==before && !f.app.flush()!! && reports.calls==reports_before,"V261 stopped standalone modifier cannot bypass key finish guard to invoke modifier listener or report");
    input::listeners::Listener[2] child_click={capture_down,click_listener};stopped_frame(f,{},child_click[..]);before=f.target.read(&f.app)!!.last;body={};
    result=consumer::dispatch(f,&map,consumer::down(input::Key.SPACE),4,&body)!!;
    check(result.consumed && !body.raw && f.target.read(&f.app)!!.last==before,"V261 focused keyboard-click wrapper precedes user capture and preserves stopped propagation");
    root[0]=faulty;stopped_frame(f,root[..]);
    check(@fault_is(consumer::dispatch(f,&map,consumer::down(input::Key.F8),5,&body),EXPECTED_INTERCEPT_FAULT) && !windows::access(f.a)!!.tree.state.key_consumer && !registry.running,"V261 fault after stopped capture unwinds raw listener and consumer scopes");
    root[0]=capture_down;stopped_frame(f,root[..]);body={};result=consumer::dispatch(f,&map,consumer::down(input::Key.F8),6,&body)!!;check(!result.consumed,"V261 recovery dispatch remains usable after raw fault");(void)f.app.flush()!!;
    current.cancel()!!;map={};input::bindings::Stroke[2] sequence={{input::Key.K,input::CONTROL},{input::Key.F5,input::CONTROL}};
    (void)map.bind_sequence(sequence[..],(ui::Action)1)!!;
    result=consumer::dispatch(f,&map,consumer::down(input::Key.K,input::CONTROL),7,&body)!!;check(result.pending,"V261 prefix retained before stopped interception");
    current=watch(f,trace,1,Mode.STOP);result=consumer::dispatch(f,&map,consumer::down(input::Key.F8),8,&body)!!;
    check(result.pending && !result.consumed && !result.commands,"V261 restored raw propagation leaves pending resolver untouched");(void)f.app.flush()!!;
    current.cancel()!!;result=consumer::dispatch(f,&map,consumer::down(input::Key.F5,input::CONTROL),9,&body)!!;check(result.commands==1 && !result.pending,"V261 untouched pending prefix completes on next unblocked stroke");(void)f.app.flush()!!;
    observer.cancel()!!;capture_down.dispose();bubble_down.dispose();up.dispose();click_listener.dispose();faulty.dispose();modifier.dispose();f.a.remove()!!;registry.close()!!;f.close();mem::free(f);
}
fn void run(){v261_stopped_capture();app_owned_without_entity();order_stop_and_reports();registration_retirement_and_ownership();modifiers_faults_and_reentry();v255_captured_focus_route();v255_current_input_preference();v257_modifier_consumer();io::printn("Registered App keystroke interception checks passed");}
