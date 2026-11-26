module typed_key_consumer_checks;
import gpui @public,gpui::typed_action,gpui::entity,gpui::app_keystroke_observation,gpui::app_keystroke_capture,gpui::keystroke_values;
import gpui::typed_app_action,gpui::app_action_capture,gpui::app_action_values;
import ui,ui::windows @public,ui::elements @public,ui::elements::timeout,ui::window::keys,ui::window::typed_actions,ui::window::action_capture;
import gpui::desktop,gpui::desktop::keys,platform::desktop,ui::views,ui::view,desktop_checks;
import input,input::bindings,input::typed_bindings,window_observation_checks,std::io,libc,ownership;
alias w=module ui::windows;alias e=module ui::elements;alias b=module input::bindings;alias t=module input::typed_bindings;
alias fakes=module window_observation_checks;
struct Trace {uint clones,calls,reports,raw,globals;uint[64] seen;input::Kind[64] raw_kind;input::Key[64] raw_key;bool propagate,fail,fail_clone,clear,remove,report_fail,cancel; t::Keymap* map;}
struct Data {uint value;Trace* trace;}
fn bool Data.equals(self,Data other)=>self.value==other.value;
fn Data? Data.clone(self){if(self.trace.fail_clone)return KEY_FAILURE~;self.trace.clones++;return self;}
excuse {KEY_FAILURE}
gpui::ActionView escaped;gpui::keystroke_values::AppView escaped_report;w::ActionBinding binding;
fn void check(bool value,String message){if(!value){io::eprintfn("TYPED KEY CONSUMER FAILED: %s",message);libc::exit(1);}}
macro bool @fault_is(#expression,fault expected){if(catch error=#expression)return error==expected;return false;}
fn t::Value make(gpui::ActionType type,Trace* trace,uint value)
{gpui::ActionOwner owner=typed_action::create{Data}(type,{value,trace})!!;return t::adopt(&owner)!!;}
fn void build(w::AnyWindowHandle window)
{
    e::Tree* tree=&w::access(window)!!.tree;
    tree.@frame({0,0,100,100},e::box((e::Key)1,0).column(0,0).on_typed_action(Data).on_action((ui::Action)42).key_context((b::Context)1);e::Frame frame)
    {
        (void)frame.add(frame.root()!!,e::box((e::Key)2,20).on_click((ui::Action)42).on_typed_action(Data))!!;
        frame.layout()!!;frame.prepaint()!!;frame.paint()!!;frame.commit()!!;
    }!!;
    e::Key[2] path={(e::Key)1,(e::Key)2};tree.focus(tree.find(path[..])!!)!!;
}
fn void? callback(action_capture::View{Trace*} capture,gpui::ActionView action,e::ActionEntry entry,w::ActionControl control,entity::Context{fakes::TargetState} model,w::Context window)
{
    Trace* trace=capture.read()!;Data data=typed_action::downcast{Data}(action)!.read()!;escaped=action;
    check(entry.typed && entry.concrete==Data && !entry.action,"Private routing slot never enters typed ActionEntry");
    trace.seen[trace.calls++]=data.value;
    if(trace.clear){(void)trace.map.clear()!;check(typed_action::downcast{Data}(action)!.read()!.value==data.value,"Dispatch pin survives map clear in callback");}
    if(trace.cancel){binding.cancel()!;(void)capture.read()!;(void)action.concrete_type()!;}
    if(trace.remove)window.remove_window()!;
    if(trace.propagate)control.propagate()!;
    if(trace.fail)return KEY_FAILURE~;
}
fn void? global_callback(app_action_capture::View{Trace*} capture,gpui::ActionView action,app_action_values::View event,gpui::AppActionControl control,gpui::App* app)
{Trace* trace=capture.read()!;trace.globals++;check(typed_action::downcast{Data}(action)!.read()!.value==9,"App fallback receives actual binding payload");control.stop_propagation()!;}
fn void? reported(app_keystroke_capture::View{Trace*} capture,keystroke_values::AppView report,gpui::App* app,w::Context window)
{
    Trace* trace=capture.read()!;escaped_report=report;w::KeystrokeInfo info=report.info()!;
    if(info.typed)
    {
        check(!info.action && info.concrete==Data,"Typed observer metadata never leaks routing slot");
        report.@with_action(;gpui::ActionView action)
        {escaped=action;trace.seen[32+trace.reports]=typed_action::downcast{Data}(action)!.read()!.value;}!;
    }
    else {check(!info.concrete || info.concrete==void,"Raw observer has no typed action");}
    trace.reports++;if(trace.remove)window.remove_window()!;if(trace.report_fail)return KEY_FAILURE~;
}
fn w::KeyDispatchResult? dispatch(fakes::Fixture* f,t::Keymap* map,input::Key key,ulong now,Trace* trace,input::Kind kind=input::Kind.KEY_DOWN,bool repeat=false)
{
    return ui::window::keys::@dispatch_typed{fakes::TargetState}(f.a,f.target,map,{.kind=kind,.key=key,.modifiers=input::CONTROL,.repeat=repeat},now;w::KeyStep step,w::KeyControl control,entity::Context{fakes::TargetState} model,w::Context window)
    {
        if(step.phase==w::KeyPhase.ACTION){check(!step.action.typed && step.action.action==(ui::Action)42,"Mixed legacy binding sees its real numeric Id");}
        if(step.phase==w::KeyPhase.RAW){trace.raw_kind[trace.raw]=step.event.kind;trace.raw_key[trace.raw++]=step.event.key;}
    };
}
fn w::KeyDispatchResult? expire(fakes::Fixture* f,t::Keymap* map,ulong now,Trace* trace)
{
    return ui::window::keys::@expire_typed{fakes::TargetState}(f.a,f.target,map,now;w::KeyStep step,w::KeyControl control,entity::Context{fakes::TargetState} model,w::Context window)
    {if(step.phase==w::KeyPhase.RAW){trace.raw_kind[trace.raw]=step.event.kind;trace.raw_key[trace.raw++]=step.event.key;}};
}
fn void typed_delivery_and_reports()
{
    fakes::Fixture* f=mem::new(fakes::Fixture);defer mem::free(f);f.init();build(f.a);Trace trace;
    gpui::ActionType type=typed_action::declare{Data}(&f.app,{.name="Data",.no_json=true})!!;
    t::Value first=make(type,&trace,3);t::Value second=make(type,&trace,9);t::Value legacy=t::legacy((ui::Action)42)!!;
    t::Keymap* map=mem::new(t::Keymap);defer mem::free(map);trace.map=map;
    (void)map.bind({input::Key.F5,input::CONTROL},first)!!;(void)map.bind({input::Key.F6,input::CONTROL},second)!!;(void)map.bind({input::Key.F7,input::CONTROL},legacy)!!;
    binding=typed_actions::on_typed_action{fakes::TargetState,Trace*}(f.a,f.target,&trace,&callback)!!;
    uint clones=trace.clones;w::KeyDispatchResult result=dispatch(f,map,input::Key.F5,0,&trace)!!;
    check(result.commands==1 && result.consumed && trace.seen[0]==3 && trace.clones==clones,"Real Window consumer hands off typed payload using private pins without semantic clone");
    check(@fault_is(escaped.concrete_type(),ownership::STALE_HANDLE),"Action view expires after actual keyboard callback");
    (void)dispatch(f,map,input::Key.F7,1,&trace)!!;
    gpui::Subscription observer=app_keystroke_observation::observe{Trace*}(&f.app,&trace,&reported)!!;
    clones=trace.clones;(void)dispatch(f,map,input::Key.F6,2,&trace)!!;
    check(trace.clones==clones+1 && !trace.reports,"Accepted typed report owns exactly one semantic clone and defers delivery");
    first.release()!!;second.release()!!;legacy.release()!!;(void)map.clear()!!;
    check(f.app.flush()!!==1 && trace.reports==1 && trace.seen[32]==9,"Report payload survives caller and map release");
    check(@fault_is(escaped_report.info(),gpui::STALE_CONTEXT) && @fault_is(escaped.concrete_type(),ownership::STALE_HANDLE),"Observer token and scoped action expire after callback");
    first=make(type,&trace,5);(void)map.bind({input::Key.F5,input::CONTROL},first)!!;trace.clear=true;
    clones=trace.clones;(void)dispatch(f,map,input::Key.F5,3,&trace)!!;check(trace.clones==clones+1,"Callback map clear preserves single report clone");trace.clear=false;
    f.app.discard_keystrokes()!!;first.release()!!;check(!w::access(f.a)!!.key_dispatch,"Discard cleans deferred packet ownership");
    first=make(type,&trace,9);(void)map.bind({input::Key.F6,input::CONTROL},first)!!;
    gpui::Subscription global=typed_app_action::on_typed_action{Trace*}(&f.app,Data,&trace,&global_callback)!!;
    trace.propagate=true;result=dispatch(f,map,input::Key.F6,4,&trace)!!;trace.propagate=false;
    check(result.commands==1 && trace.globals==1,"Typed Element propagation reaches matching App fallback once");(void)f.app.flush()!!;global.cancel()!!;
    trace.report_fail=true;(void)dispatch(f,map,input::Key.F6,5,&trace)!!;check(@fault_is(f.app.flush(),KEY_FAILURE),"Observer fault releases owned typed packet");trace.report_fail=false;
    trace.fail=true;check(@fault_is(dispatch(f,map,input::Key.F6,6,&trace),KEY_FAILURE) && !w::access(f.a)!!.key_dispatch,"Action callback fault unwinds dispatch pin");trace.fail=false;
    trace.fail_clone=true;check(@fault_is(dispatch(f,map,input::Key.F6,7,&trace),KEY_FAILURE) && !w::access(f.a)!!.key_dispatch,"Report clone fault cleans dispatch and reserved packets after callback");trace.fail_clone=false;
    trace.cancel=true;(void)dispatch(f,map,input::Key.F6,8,&trace)!!;trace.cancel=false;(void)f.app.flush()!!;
    check(!w::access(f.a)!!.typed_action_consumer,"Self cancellation retires capture after keyboard callback");
    binding=typed_actions::on_typed_action{fakes::TargetState,Trace*}(f.a,f.target,&trace,&callback)!!;trace.remove=true;
    clones=trace.clones;result=dispatch(f,map,input::Key.F6,9,&trace)!!;trace.remove=false;
    check(result.retired && @fault_is(f.a.info(),w::STALE_WINDOW) && trace.clones==clones+1 && f.app.flush()!!==0,"Callback Window removal releases in-flight pins and retires its cloned accepted report");
    observer.cancel()!!;map.release()!!;first.release()!!;f.close();
}
fn void rematch_and_retirement()
{
    fakes::Fixture* f=mem::new(fakes::Fixture);defer mem::free(f);f.init();build(f.a);Trace trace;
    gpui::ActionType type=typed_action::declare{Data}(&f.app,{.name="Data",.no_json=true})!!;
    t::Value first=make(type,&trace,1);t::Value second=make(type,&trace,2);t::Value third=make(type,&trace,3);
    t::Keymap* map=mem::new(t::Keymap);defer mem::free(map);trace.map=map;
    b::Stroke[3] chord={{input::Key.K,input::CONTROL},{input::Key.C,input::CONTROL},{input::Key.D,input::CONTROL}};
    (void)map.bind(chord[0],first)!!;(void)map.bind_sequence(chord[..],third)!!;
    binding=typed_actions::on_typed_action{fakes::TargetState,Trace*}(f.a,f.target,&trace,&callback)!!;
    check(dispatch(f,map,input::Key.K,0,&trace)!!.pending,"Real Window captures ambiguous prefix");
    gpui::WeakAction old=w::access(f.a)!!.typed_keymap.values[0].typed.downgrade()!!;
    (void)map.bind(chord[0],second)!!;first.release()!!;
    check(expire(f,map,999,&trace)!!.pending,"Early expiry keeps original deadline");gpui::ActionOwner pending=old.upgrade()!!;pending.release()!!;
    check(expire(f,map,1000,&trace)!!.commands==1 && trace.seen[0]==2 && @fault_is(old.upgrade(),ownership::STALE_HANDLE),"Timeout rematches current replacement and releases old pending snapshot");
    check(dispatch(f,map,input::Key.K,1010,&trace)!!.pending,"Next prefix starts");
    (void)dispatch(f,map,input::Key.K,1011,&trace,input::Kind.KEY_UP)!!;
    (void)map.clear()!!;uint raw=trace.raw;
    check(!expire(f,map,2010,&trace)!!.pending && trace.raw==raw+2 && trace.raw_kind[raw]==input::Kind.KEY_DOWN && trace.raw_kind[raw+1]==input::Kind.KEY_UP,"Map clear replays pending press/release packets in order");
    // B619/V299: interleaved packets must retain their original ordinal.
    (void)map.bind_sequence(chord[..],third)!!;
    (void)dispatch(f,map,input::Key.K,2020,&trace)!!;(void)dispatch(f,map,input::Key.C,2021,&trace)!!;
    (void)dispatch(f,map,input::Key.K,2022,&trace,input::Kind.KEY_UP)!!;
    (void)dispatch(f,map,input::Key.C,2023,&trace,input::Kind.KEY_DOWN,true)!!;
    (void)map.clear()!!;raw=trace.raw;(void)expire(f,map,3021,&trace)!!;
    check(trace.raw==raw+4 && trace.raw_key[raw]==input::Key.K && trace.raw_key[raw+1]==input::Key.C && trace.raw_key[raw+2]==input::Key.K && trace.raw_kind[raw+2]==input::Kind.KEY_UP && trace.raw_key[raw+3]==input::Key.C,"B619 map clear replays down K/down C/up K/repeat C in original order");
    (void)map.bind_sequence(chord[..],third)!!;
    (void)dispatch(f,map,input::Key.K,3100,&trace)!!;(void)dispatch(f,map,input::Key.C,3101,&trace)!!;
    (void)dispatch(f,map,input::Key.K,3102,&trace,input::Kind.KEY_UP)!!;
    (void)dispatch(f,map,input::Key.C,3103,&trace,input::Kind.KEY_DOWN,true)!!;
    (void)map.clear()!!;(void)map.bind(chord[0],second)!!;(void)map.bind(chord[1],third)!!;
    trace.propagate=true;raw=trace.raw;(void)expire(f,map,4101,&trace)!!;trace.propagate=false;
    check(trace.raw==raw+4 && trace.raw_key[raw]==input::Key.K && trace.raw_key[raw+1]==input::Key.C && trace.raw_key[raw+2]==input::Key.K && trace.raw_kind[raw+2]==input::Kind.KEY_UP && trace.raw_key[raw+3]==input::Key.C,"B619 unhandled rematched commands replay interleaved packets without regrouping");
    (void)map.clear()!!;
    (void)map.bind(chord[0],second)!!;(void)map.bind_sequence(chord[..],third)!!;
    (void)dispatch(f,map,input::Key.K,6020,&trace)!!;(void)dispatch(f,map,input::Key.C,6021,&trace)!!;
    (void)map.clear()!!;(void)map.bind(chord[0],second)!!;(void)map.bind(chord[1],third)!!;
    uint calls=trace.calls;raw=trace.raw;w::KeyDispatchResult result=dispatch(f,map,input::Key.X,6022,&trace)!!;
    check(result.commands==2 && trace.calls==calls+2 && trace.seen[calls]==2 && trace.seen[calls+1]==3 && trace.raw==raw+1,"Current-map rematch emits two payloads before retrying fresh raw input once");
    (void)map.clear()!!;(void)map.bind(chord[0],second)!!;(void)map.bind_sequence(chord[..],third)!!;
    (void)dispatch(f,map,input::Key.K,6030,&trace)!!;check(w::access(f.a)!!.typed_keymap!=null,"Pending map owns pins");
    (void)w::access(f.a)!!.tree.cancel_chords()!!;check(!w::access(f.a)!!.typed_keymap,"Tree cancellation immediately releases pending map pins");
    (void)dispatch(f,map,input::Key.K,6040,&trace)!!;w::access(f.a)!!.tree.invalidate_layout()!!;
    check(!w::access(f.a)!!.typed_keymap,"Layout invalidation immediately releases pending pins");build(f.a);
    (void)dispatch(f,map,input::Key.K,6050,&trace)!!;map.release()!!;second.release()!!;third.release()!!;
    f.a.remove()!!;check(@fault_is(f.a.info(),w::STALE_WINDOW),"Removing pending Window releases map and clears retirement callback");f.close();
}
ulong tick;
fn ulong ticks()=>tick;
fn void rematch_timers()
{
    fakes::Fixture* f=mem::new(fakes::Fixture);defer mem::free(f);f.init();f.app.clock=&ticks;tick=0;build(f.a);Trace trace;
    gpui::ActionType type=typed_action::declare{Data}(&f.app,{.name="Data",.no_json=true})!!;
    t::Value first=make(type,&trace,1);t::Value second=make(type,&trace,2);
    t::Keymap* map=mem::new(t::Keymap);defer mem::free(map);map.routing.timeout_policy=b::TimeoutPolicy.NEEDED;
    b::Stroke[2] chord={{input::Key.K,input::CONTROL},{input::Key.C,input::CONTROL}};
    (void)map.bind_sequence(chord[..],second)!!;
    binding=typed_actions::on_typed_action{fakes::TargetState,Trace*}(f.a,f.target,&trace,&callback)!!;
    check(dispatch(f,map,input::Key.K,0,&trace)!!.pending && !w::access(f.a)!!.tree.chord_status(0)!!.has_timeout,"Needed-only pure prefix begins untimed");
    (void)map.bind(chord[0],first)!!;
    check(dispatch(f,map,input::Key.K,1,&trace,input::Kind.KEY_UP)!!.pending && w::access(f.a)!!.tree.chord_wait(1)!!==1000,"Rematch adding exact fallback starts a valid timeout");
    check(expire(f,map,1001,&trace)!!.commands==1 && trace.seen[0]==1,"Newly timed rematch dispatches exact fallback");
    tick=2000;(void)dispatch(f,map,input::Key.K,2000,&trace)!!;
    entity::Entity{fakes::TargetState} owner=f.targets.new((fakes::TargetState){})!!;
    tick=2500;check(timeout::set_paused{fakes::TargetState}(&w::access(f.a)!!.tree,owner,true,tick)!!,"Pause retains remaining timeout");
    (void)map.bind(chord[0],second)!!;tick=3000;owner.release()!!;
    check(expire(f,map,3400,&trace)!!.pending && w::access(f.a)!!.tree.chord_wait(3400)!!==100,"Map change refreshes released pause owner using actual release time");
    check(expire(f,map,3500,&trace)!!.commands==1 && trace.seen[1]==2,"Released-owner rematch expires at preserved deadline");
    map.release()!!;first.release()!!;second.release()!!;f.close();
}
fn void partial_rematch_order()
{
    fakes::Fixture* f=mem::new(fakes::Fixture);defer mem::free(f);f.init();build(f.a);Trace trace;
    gpui::ActionType type=typed_action::declare{Data}(&f.app,{.name="Data",.no_json=true})!!;
    t::Value first=make(type,&trace,1);t::Value second=make(type,&trace,2);
    t::Keymap* map=mem::new(t::Keymap);defer mem::free(map);
    b::Stroke[3] old={{input::Key.K,input::CONTROL},{input::Key.C,input::CONTROL},{input::Key.D,input::CONTROL}};
    b::Stroke[2] next={{input::Key.C,input::CONTROL},{input::Key.E,input::CONTROL}};
    binding=typed_actions::on_typed_action{fakes::TargetState,Trace*}(f.a,f.target,&trace,&callback)!!;
    (void)map.bind_sequence(old[..],second)!!;(void)dispatch(f,map,input::Key.K,0,&trace)!!;(void)dispatch(f,map,input::Key.C,1,&trace)!!;
    (void)dispatch(f,map,input::Key.K,2,&trace,input::Kind.KEY_UP)!!;
    (void)map.clear()!!;(void)map.bind(old[0],first)!!;(void)map.bind_sequence(next[..],second)!!;
    trace.propagate=true;(void)dispatch(f,map,input::Key.C,3,&trace,input::Kind.KEY_UP)!!;
    check(trace.raw==1 && trace.raw_key[0]==input::Key.K,"Partial rematch defers crossing release behind retained suffix");
    (void)dispatch(f,map,input::Key.E,4,&trace)!!;
    check(trace.raw==5 && trace.raw_key[1]==input::Key.C && trace.raw_key[2]==input::Key.K && trace.raw_kind[2]==input::Kind.KEY_UP && trace.raw_key[3]==input::Key.C && trace.raw_kind[3]==input::Kind.KEY_UP && trace.raw_key[4]==input::Key.E,"Unhandled retained suffix replays press/crossing release/release/new key in original ordinal");
    trace.propagate=false;(void)map.clear()!!;(void)map.bind_sequence(old[..],second)!!;
    (void)dispatch(f,map,input::Key.K,10,&trace)!!;(void)dispatch(f,map,input::Key.C,11,&trace)!!;
    (void)dispatch(f,map,input::Key.K,12,&trace,input::Kind.KEY_UP)!!;
    (void)map.clear()!!;(void)map.bind(old[0],first)!!;(void)map.bind_sequence(next[..],second)!!;
    uint raw=trace.raw;(void)dispatch(f,map,input::Key.C,13,&trace,input::Kind.KEY_UP)!!;
    check(trace.raw==raw && w::access(f.a)!!.tree.state.chords.count==2,"Accepted rematched prefix suppresses its crossing release while retaining suffix press/release");
    (void)dispatch(f,map,input::Key.E,14,&trace)!!;check(trace.raw==raw,"Accepted retained suffix suppresses only its own original packets");
    map.release()!!;first.release()!!;second.release()!!;f.close();
}
alias host=module gpui::desktop;alias native_fake=module desktop_checks;
fn void? host_render(entity::Context{native_fake::Model} model,e::ComposeContext context)
{(void)model.read()!;(void)context.add(e::box((e::Key)3,20).on_typed_action(Data).on_click((ui::Action)42).on_action((ui::Action)42))!;}
fn void? host_callback(action_capture::View{Trace*} capture,gpui::ActionView action,e::ActionEntry entry,w::ActionControl control,entity::Context{native_fake::Model} model,w::Context window)
{Trace* trace=capture.read()!;trace.seen[trace.calls++]=typed_action::downcast{Data}(action)!.read()!.value;if(trace.fail)return KEY_FAILURE~;}
fn void real_host_ticket()
{
    gpui::App* app=mem::new(gpui::App);defer mem::free(app);app.init()!!;
    entity::Store{native_fake::Model} store;store.init(app)!!;ui::views::Registry views;views.init(app)!!;
    entity::Entity{native_fake::Model} model=store.new({12})!!;
    entity::Entity{native_fake::Model} root_model=model.clone()!!;
    ui::view::View{native_fake::Model} root=ui::view::adopt{native_fake::Model}(app,&root_model,&host_render)!!;
    ui::views::AnyView erased=ui::view::erase{native_fake::Model}(&views,&root)!!;
    host::Host desktop;native_fake::Trace* native=mem::new(native_fake::Trace);defer mem::free(native);native.host=&desktop;
    host::init_driver(&desktop,app,native_fake::ops(native))!!;w::AnyWindowHandle window=desktop.open(&erased,"Typed keys",100,80)!!;
    host::RoutedBatch* batch=mem::new(host::RoutedBatch);defer mem::free(batch);(void)desktop.next(batch,false)!!;e::Key[3] focus_path={(e::Key)1,(e::Key)2,(e::Key)3};w::access(window)!!.tree.focus(window.find(focus_path[..])!!)!!;
    Trace trace;gpui::ActionType type=typed_action::declare{Data}(app,{.name="Data",.no_json=true})!!;
    t::Value value=make(type,&trace,17);t::Keymap* map=mem::new(t::Keymap);defer mem::free(map);(void)map.bind({input::Key.F5,input::CONTROL},value)!!;
    w::ActionBinding consumer=typed_actions::on_typed_action{native_fake::Model,Trace*}(window,model,&trace,&host_callback)!!;
    native_fake::Terminal* terminal=&native.terminals[0];
    terminal.events[0]={.kind=input::Kind.KEY_DOWN,.key=input::Key.F5,.modifiers=input::CONTROL,.key_ticket={1,1}};terminal.count=1;
    check(desktop.next(batch,false)!!==host::Step.INPUT,"Host publishes real typed key ticket through private driver");
    w::KeyDispatchResult result=gpui::desktop::keys::@dispatch_typed{native_fake::Model}(&desktop,batch,0,model,map,0;w::KeyStep step,w::KeyControl control,entity::Context{native_fake::Model} context,w::Context current){}!!;
    check(result.commands==1 && result.consumed && trace.calls==1 && trace.seen[0]==17 && native.keys==1 && !w::access(window)!!.desktop.pending.present(),"Host key packet delivers payload and acknowledges actual consumed decision once");
    check(@fault_is(gpui::desktop::keys::@dispatch_typed{native_fake::Model}(&desktop,batch,0,model,map,1;w::KeyStep step,w::KeyControl control,entity::Context{native_fake::Model} context,w::Context current){},input::STALE_KEY) && trace.calls==1,"Duplicate native ticket cannot replay typed callback");
    terminal.events[0]={.kind=input::Kind.KEY_DOWN,.key=input::Key.F5,.modifiers=input::CONTROL,.key_ticket={1,2}};terminal.count=1;(void)desktop.next(batch,false)!!;
    terminal.fail_key=true;
    check(@fault_is(gpui::desktop::keys::@dispatch_typed{native_fake::Model}(&desktop,batch,0,model,map,2;w::KeyStep step,w::KeyControl control,entity::Context{native_fake::Model} context,w::Context current){},native_fake::KEY_FAILED) && trace.calls==2,"Native send failure follows one actual payload delivery");
    terminal.fail_key=false;desktop.retry_key_decision(window)!!;check(trace.calls==2 && native.keys==2,"Native acknowledgement retry never reruns typed delivery");
    terminal.events[0]={.kind=input::Kind.KEY_DOWN,.key=input::Key.F5,.modifiers=input::CONTROL,.key_ticket={1,3}};terminal.count=1;(void)desktop.next(batch,false)!!;trace.fail=true;
    check(@fault_is(gpui::desktop::keys::@dispatch_typed{native_fake::Model}(&desktop,batch,0,model,map,3;w::KeyStep step,w::KeyControl control,entity::Context{native_fake::Model} context,w::Context current){},KEY_FAILURE) && native.keys==3 && !w::access(window)!!.key_dispatch,"Typed callback fault conservatively settles native ticket and releases dispatch pin");
    map.release()!!;value.release()!!;consumer.cancel()!!;desktop.close()!!;views.close()!!;model.release()!!;store.close()!!;app.close()!!;
}
fn void run(){typed_delivery_and_reports();rematch_and_retirement();rematch_timers();partial_rematch_order();real_host_ticket();io::printn("Typed Window/Host key consumer checks passed");}
