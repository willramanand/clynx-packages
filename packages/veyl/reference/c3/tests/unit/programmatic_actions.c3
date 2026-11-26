module programmatic_action_checks;
import gpui @public,gpui::entity,gpui::app_action,gpui::app_action_values,gpui::app_action_capture;
import ui,ui::windows @public,ui::elements @public,ui::window::actions,ui::window::action_capture,ui::window::keys;
import input,input::bindings,window_observation_checks @public,std::io,libc;
import gpui::desktop @public,gpui::desktop::keys,ui::view,ui::views,desktop_checks @public;
import gpui::app_keystroke_observation,gpui::app_keystroke_capture,gpui::keystroke_values;
alias w=module ui::windows;alias e=module ui::elements;alias fakes=module window_observation_checks;
struct Trace {uint calls,global_calls,drops,clones,reports;bool propagate,fail,cancel,replace,retire;e::ActionPhase[64] phases;}
struct Payload {Trace* trace;uint delta;}
struct Owned {Trace* trace;bool live;}
w::ActionBinding current;w::ActionControl escaped;excuse {ACTION_FAILED}
fn void check(bool value,String message){if(!value){io::eprintfn("PROGRAMMATIC ACTION FAILED: %s",message);libc::exit(1);}}
macro bool @fault_is(#expression,fault expected){if(catch error=#expression)return error==expected;return false;}
fn void Owned.dispose(&self){if(self.live){self.trace.drops++;*self={};}}
fn Owned? Owned.clone(self){self.trace.clones++;return self;}
fn void? callback(action_capture::View{Payload} capture,e::ActionEntry entry,w::ActionControl control,entity::Context{fakes::TargetState} model,w::Context window)
{
    Payload value=capture.read()!;Trace* trace=value.trace;trace.phases[trace.calls++]=entry.phase;escaped=control;
    fakes::TargetState state=model.read()!;state.last+=value.delta;state.marker=(uint)entry.handler.slot;model.set(state)!;
    if(trace.cancel){current.cancel()!;(void)capture.read()!;}
    if(trace.replace)
    {
        trace.replace=false;current.cancel()!;fakes::Target target=model.entity()!;defer target.release()!!;
        current=actions::on_action{fakes::TargetState,Payload}(window.handle,target,{trace,100},&callback)!;
        (void)capture.read()!;control.propagate()!;
    }
    if(trace.retire)window.remove_window()!;
    if(trace.propagate)control.propagate()!;
    if(trace.fail)return ACTION_FAILED~;
}
fn void? owned_callback(action_capture::View{Owned} capture,e::ActionEntry entry,w::ActionControl control,entity::Context{fakes::TargetState} model,w::Context window)
{Owned value=capture.clone_owned()!;value.trace.calls++;value.dispose();}
fn void? global_callback(app_action_capture::View{Payload} capture,app_action_values::View event,gpui::AppActionControl control,gpui::App* app)
{capture.read()!.trace.global_calls++;}
fn void? report_callback(app_keystroke_capture::View{Payload} capture,keystroke_values::AppView event,gpui::App* app,w::Context window)
{capture.read()!.trace.reports++;}
fn void build(w::AnyWindowHandle window,gpui::FocusHandle first,gpui::FocusHandle second,bool moved=false,bool omit=false,bool capture=false)
{
    e::Tree* tree=&w::access(window)!!.tree;
    e::Element root=e::box((e::Key)1,0).column(0,0).on_action((ui::Action)1);if(capture)root=root.capture_action((ui::Action)1);
    tree.@frame({0,0,100,100},root;e::Frame frame)
    {
        if(!omit)(void)frame.add(frame.root()!!,e::box(moved?(e::Key)5:(e::Key)2,20).track_focus(first).on_action((ui::Action)1))!!;
        (void)frame.add(frame.root()!!,e::box((e::Key)3,20).track_focus(second).on_action((ui::Action)1))!!;
        frame.layout()!!;frame.prepaint()!!;frame.paint()!!;frame.commit()!!;
    }!!;
}
fn void run()
{
    fakes::Fixture* f=mem::new(fakes::Fixture);defer mem::free(f);f.init();Trace trace;
    gpui::FocusHandle first=f.app.focus_handle()!!;gpui::FocusHandle second=f.app.focus_handle()!!;
    build(f.a,first,second);f.a.focus(first)!!;
    check(f.a.is_action_available((ui::Action)1)!! && f.a.is_action_available_in((ui::Action)1,second)!! && !trace.calls,"Availability inspects committed registrations without callbacks");
    check(@fault_is(f.a.dispatch_action((ui::Action)1),w::MISSING_ACTION_CONSUMER),"Element delivery requires explicit actual callback bridge");
    current=actions::on_action{fakes::TargetState,Payload}(f.a,f.target,{&trace,10},&callback)!!;
    gpui::Subscription global=app_action::on_action{Payload}(&f.app,(ui::Action)1,{&trace,0},&global_callback)!!;
    (void)f.a.dispatch_action((ui::Action)1)!!;check(!trace.calls,"Request defers actual model mutation");
    f.a.focus(second)!!;build(f.a,first,second,true);
    check(f.app.flush()!!==1 && trace.calls==1 && f.target.read(&f.app)!!.last==10 && !trace.global_calls,"Deferred request rebinds captured logical focus in current frame, accepts actual Element and suppresses globals");
    e::Key[2] path={(e::Key)1,(e::Key)5};check(f.target.read(&f.app)!!.marker==f.a.find(path[..])!!.slot,"Captured focus identity follows changed committed binding");
    check(@fault_is(escaped.propagate(),w::STALE_WINDOW_SCOPE),"Escaped action control expires");
    f.a.focus(first)!!;(void)f.a.dispatch_action((ui::Action)1)!!;build(f.a,first,second,true,true);
    (void)f.app.flush()!!;check(f.target.read(&f.app)!!.marker==w::access(f.a)!!.tree.state.action_root.slot,"Missing captured focus falls back to committed root");
    input::bindings::Keymap map;(void)map.bind({input::Key.F5,(input::Modifiers)0},(ui::Action)1)!!;uint lexical;
    w::KeyDispatchResult result=ui::window::keys::@dispatch{fakes::TargetState}(f.a,f.target,&map,{.kind=input::Kind.KEY_DOWN,.key=input::Key.F5},0;w::KeyStep step,w::KeyControl control,entity::Context{fakes::TargetState} model,w::Context window)
    {if(step.phase==w::KeyPhase.ACTION)lexical++;}!!;
    check(result.commands==1 && result.consumed && !result.raw_steps && !lexical && trace.calls==3,"Keyboard uses registered actual consumer once and suppresses lexical duplicate");
    trace.propagate=true;(void)f.a.dispatch_action((ui::Action)1)!!;(void)f.app.flush()!!;check(trace.global_calls==1,"Propagating complete Element route reaches existing App bubble");trace.propagate=false;
    build(f.a,first,second,true);f.a.focus(second)!!;
    trace.replace=true;uint prior=f.target.read(&f.app)!!.last;
    (void)f.a.dispatch_action((ui::Action)1)!!;(void)f.app.flush()!!;
    check(f.target.read(&f.app)!!.last==prior+110,"Cancellation and re-registration keep old callback scope valid and route next handler through new generation");
    build(f.a,first,second,true,false,true);f.a.focus(second)!!;uint at=trace.calls;prior=f.target.read(&f.app)!!.last;
    (void)f.a.dispatch_action((ui::Action)1)!!;(void)f.app.flush()!!;
    check(trace.calls==at+2 && trace.phases[at]==e::ActionPhase.CAPTURE && trace.phases[at+1]==e::ActionPhase.BUBBLE && f.target.read(&f.app)!!.last==prior+200,"Actual capture runs before focused bubble with source propagation defaults");
    build(f.a,first,second,true);
    trace.fail=true;(void)f.a.dispatch_action((ui::Action)1)!!;check(@fault_is(f.app.flush(),ACTION_FAILED) && !w::access(f.a)!!.action_dispatch && !w::access(f.a)!!.action_consumer.running,"Fault clears active callback and model scopes");trace.fail=false;
    trace.cancel=true;(void)f.a.dispatch_action((ui::Action)1)!!;(void)f.app.flush()!!;check(!current.window.registry && !w::access(f.a)!!.action_consumer,"Self cancellation drops bridge after callback");trace.cancel=false;
    current=actions::on_action{fakes::TargetState,Payload}(f.a,f.target,{&trace,1},&callback)!!;
    gpui::Deferred missing=f.a.dispatch_action((ui::Action)1)!!;current.cancel()!!;
    check(@fault_is(f.app.flush(),w::MISSING_ACTION_CONSUMER) && missing.status()!!.phase==gpui::DeferredPhase.FAILED,"Consumer removal before delivery records checked deferred failure");
    fakes::Target temporary=f.targets.new((fakes::TargetState){})!!;
    current=actions::on_action{fakes::TargetState,Payload}(f.a,temporary,{&trace,1},&callback)!!;temporary.release()!!;
    gpui::Deferred expired=f.a.dispatch_action((ui::Action)1)!!;bool failed;
    if(catch error=f.app.flush())failed=true;
    check(failed && expired.status()!!.phase==gpui::DeferredPhase.FAILED && !w::access(f.a)!!.action_dispatch && !w::access(f.a)!!.action_consumer.running,"Expired weak typed model fails checked delivery and unwinds callback state");current.cancel()!!;
    Owned owned={&trace,true};current=actions::adopt{fakes::TargetState,Owned}(f.a,f.target,&owned,&owned_callback)!!;check(!owned.live,"Adoption consumes owned capture explicitly");
    (void)f.a.dispatch_action((ui::Action)1)!!;(void)f.app.flush()!!;current.cancel()!!;check(trace.clones==1 && trace.drops==2,"Scoped clone and cancellation each drop once");
    owned={&trace,true};current=actions::clone{fakes::TargetState,Owned}(f.a,f.target,owned,&owned_callback)!!;owned.dispose();
    uint before=trace.calls;uint globals=trace.global_calls;(void)f.a.dispatch_action((ui::Action)1)!!;f.a.remove()!!;
    f.a=f.new_window();build(f.a,first,second);f.a.focus(second)!!;(void)f.app.flush()!!;
    check(trace.calls==before && trace.global_calls==globals && trace.drops==4,"Removed queued generation cancels callback and globals without redirecting to replacement slot");
    first.release()!!;second.release()!!;f.close();host_completion();io::printfn("Programmatic action focused checks passed");
}

struct HostModel {uint height;gpui::WeakFocusHandle focus;}
struct HostFixture {gpui::App app;entity::Store{HostModel} store;entity::Entity{HostModel} model;ui::views::Registry views;gpui::desktop::Host host;desktop_checks::Trace native;gpui::desktop::RoutedBatch batch;}
fn void? host_render(entity::Context{HostModel} model,e::ComposeContext builder)
{HostModel value=model.read()!;gpui::FocusHandle focus=value.focus.upgrade()!;defer focus.release()!!;(void)builder.add(e::box((e::Key)3,20).track_focus(focus).on_action((ui::Action)1))!;}
fn void? host_action(action_capture::View{Payload} capture,e::ActionEntry entry,w::ActionControl control,entity::Context{HostModel} model,w::Context window)
{Payload payload=capture.read()!;payload.trace.calls++;HostModel value=model.read()!;value.height+=payload.delta;model.set(value)!;}
fn void host_completion()
{
    HostFixture* f=mem::new(HostFixture);defer mem::free(f);f.app.init()!!;f.store.init(&f.app)!!;f.views.init(&f.app)!!;gpui::FocusHandle focus=f.app.focus_handle()!!;f.model=f.store.new({1,focus.downgrade()!!})!!;
    entity::Entity{HostModel} root_model=f.model.clone()!!;
    ui::view::View{HostModel} root=ui::view::adopt{HostModel}(&f.app,&root_model,&host_render)!!;
    ui::views::AnyView erased=ui::view::erase{HostModel}(&f.views,&root)!!;
    f.native.host=&f.host;gpui::desktop::init_driver(&f.host,&f.app,desktop_checks::ops(&f.native))!!;
    w::AnyWindowHandle window=f.host.open(&erased,"Programmatic",100,80)!!;
    check(f.host.next(&f.batch,false)!!==gpui::desktop::Step.INPUT,"Host initial batch");
    e::Key[3] path={(e::Key)1,(e::Key)2,(e::Key)3};window.focus(focus)!!;
    Trace trace;w::ActionBinding binding=actions::on_action{HostModel,Payload}(window,f.model,{&trace,1},&host_action)!!;
    gpui::Subscription report=app_keystroke_observation::observe{Payload}(&f.app,{&trace,0},&report_callback)!!;
    input::bindings::Keymap map;(void)map.bind({input::Key.F5,(input::Modifiers)0},(ui::Action)1)!!;
    desktop_checks::Terminal* terminal=&f.native.terminals[0];terminal.events[0]={.kind=input::Kind.KEY_DOWN,.key=input::Key.F5,.key_ticket={1,1}};terminal.count=1;
    check(f.host.next(&f.batch,false)!!==gpui::desktop::Step.INPUT,"Host publishes key ticket");
    (void)window.dispatch_action((ui::Action)1)!!;(void)f.app.flush()!!;
    check(trace.calls==1 && !trace.reports && !f.native.keys && w::access(window)!!.desktop.pending.present(),"Programmatic delivery does not spend pending native ticket or fabricate keystroke report");
    uint lexical;w::KeyDispatchResult result=gpui::desktop::keys::@dispatch{HostModel}(&f.host,&f.batch,0,f.model,&map,1;w::KeyStep step,w::KeyControl control,entity::Context{HostModel} model,w::Context context)
    {if(step.phase==w::KeyPhase.ACTION)lexical++;}!!;
    check(result.commands==1 && result.consumed && !lexical && trace.calls==2 && f.native.keys==1 && !w::access(window)!!.desktop.pending.present() && f.model.read(&f.app)!!.height==3,"Registered keyboard callback mutates real model and Host completes ticket once");
    (void)f.app.flush()!!;check(trace.reports==1,"Registered keyboard delivery retains exactly one real completed keystroke report");
    input::bindings::Stroke[2] sequence={{input::Key.K,input::CONTROL},{input::Key.R,input::CONTROL}};(void)map.bind_sequence(sequence[..],(ui::Action)1)!!;
    terminal.events[0]={.kind=input::Kind.KEY_DOWN,.key=input::Key.K,.modifiers=input::CONTROL,.key_ticket={1,2}};terminal.count=1;
    check(f.host.next(&f.batch,false)!!==gpui::desktop::Step.INPUT,"Host publishes prefix ticket");
    result=gpui::desktop::keys::@dispatch{HostModel}(&f.host,&f.batch,0,f.model,&map,2;w::KeyStep step,w::KeyControl control,entity::Context{HostModel} model,w::Context context){}!!;
    check(result.pending,"Host prefix enters pending chord");
    e::State* state=w::access(window)!!.tree.state;uint buffered=state.chords.resolver.buffered.count;uint packets=state.chords.count;uint keys=f.native.keys;
    ulong serial=f.app.window_lifecycle && f.app.window_lifecycle.keys?f.app.window_lifecycle.keys.serial:0;
    (void)window.dispatch_action((ui::Action)1)!!;(void)f.app.flush()!!;
    check(state.chords.resolver.buffered.count==buffered && state.chords.count==packets && f.native.keys==keys && trace.reports==1 && (!f.app.window_lifecycle || !f.app.window_lifecycle.keys || f.app.window_lifecycle.keys.serial==serial),"Programmatic delivery preserves pending chord, native acknowledgements and keystroke report serial");
    report.cancel()!!;f.host.close()!!;f.views.close()!!;f.model.release()!!;f.store.close()!!;focus.release()!!;f.app.close()!!;
}
