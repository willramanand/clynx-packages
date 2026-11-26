module window_typed_named_key_checks;
import gpui @public,gpui::typed_action,gpui::entity,gpui::app_keystroke_observation,gpui::app_keystroke_capture,gpui::keystroke_values;
import ui,ui::windows @public,ui::elements @public,ui::window::keys,ui::window::typed_actions,ui::window::action_capture;
import gpui::desktop @public,gpui::desktop::keys,platform::desktop,ui::views,ui::view,desktop_checks;
import input,input::bindings,input::typed_bindings,input::typed_named_bindings,input::context,input::keyboard,platform,window_observation_checks,ownership,std::io,libc;
alias w=module ui::windows;alias e=module ui::elements;alias b=module input::bindings;alias t=module input::typed_bindings;alias n=module input::typed_named_bindings;
alias fakes=module window_observation_checks;alias host=module gpui::desktop;alias native=module desktop_checks;
excuse {CLONE_FAILED,CALLBACK_FAILED}
struct Trace {uint clones,calls,reports,raw,numeric,accept;uint[128] values;input::Key[128] keys;input::Kind[128] kinds;bool fail_clone,fail,clear,propagate,intercept_clear;n::NamedKeymap* map;}
struct Payload {uint value;Trace* trace;}
fn bool Payload.equals(self,Payload other)=>self.value==other.value;
fn Payload? Payload.clone(self){if(self.trace.fail_clone)return CLONE_FAILED~;self.trace.clones++;return self;}
gpui::ActionView escaped;gpui::keystroke_values::AppView escaped_report;gpui::ActionOwner report_owner;
fn void check(bool yes,String message){if(!yes){io::eprintfn("TYPED NAMED WINDOW FAILED: %s",message);libc::exit(1);}}
macro bool @fault_is(#expression,fault expected){if(catch error=#expression)return error==expected;return false;}
const K=(b::Stroke){input::Key.K,input::CONTROL};const C=(b::Stroke){input::Key.C,input::CONTROL};const D=(b::Stroke){input::Key.D,input::CONTROL};
fn t::Value make(gpui::ActionType type,Trace* trace,uint value){gpui::ActionOwner owner=typed_action::create{Payload}(type,{value,trace})!!;return t::adopt(&owner)!!;}
fn void build(w::AnyWindowHandle window,String editor="Editor mode=insert",String workspace="Workspace enabled")
{
    e::Tree* tree=&w::access(window)!!.tree;
    input::context::KeyContext root_context=input::context::parse_context(workspace)!!;
    input::context::KeyContext child_context=input::context::parse_context(editor)!!;
    tree.@frame({0,0,100,100},e::box((e::Key)1,0).column(0,0).on_typed_action(Payload).on_action((ui::Action)42).key_context((b::Context)91);e::Frame frame)
    {
        frame.named_context(frame.root()!!,&root_context)!!;
        e::Node child=frame.add(frame.root()!!,e::box((e::Key)2,20).column(0,0).on_typed_action(Payload).key_context((b::Context)92))!!;
        frame.named_context(child,&child_context)!!;
        (void)frame.add(child,e::box((e::Key)3,20).on_click((ui::Action)42))!!;
        frame.layout()!!;frame.prepaint()!!;frame.paint()!!;frame.commit()!!;
    }!!;
    e::Key[3] path={(e::Key)1,(e::Key)2,(e::Key)3};tree.focus(tree.find(path[..])!!)!!;
}
fn void? callback(action_capture::View{Trace*} capture,gpui::ActionView action,e::ActionEntry entry,w::ActionControl control,entity::Context{fakes::TargetState} model,w::Context window)
{
    Trace* trace=capture.read()!;Payload value=typed_action::downcast{Payload}(action)!.read()!;escaped=action;
    check(entry.typed && entry.concrete==Payload && !entry.action,"Concrete callback never exposes private slot IDs");trace.values[trace.calls++]=value.value;
    if(trace.clear){(void)trace.map.clear()!;check(typed_action::downcast{Payload}(action)!.read()!.value==value.value,"Pinned action survives source clear in callback");}
    if(trace.fail)return CALLBACK_FAILED~;
    if(trace.propagate || (trace.accept && trace.accept!=value.value))control.propagate()!;
}
fn void? reported(app_keystroke_capture::View{Trace*} capture,keystroke_values::AppView report,gpui::App* app,w::Context window)
{
    Trace* trace=capture.read()!;escaped_report=report;w::KeystrokeInfo info=report.info()!;
    if(info.typed)
    {
        check(!info.action && info.concrete==Payload,"Owned named report exposes concrete type without routing ID");
        b::ScopePath* scopes=mem::new(b::ScopePath);defer mem::free(scopes);report.contexts(scopes)!;
        check(scopes.count==2 && scopes.storage[0].numeric==(b::Context)91 && scopes.storage[1].numeric==(b::Context)92,"Report preserves full committed named and numeric frames");
        report.@with_action(;gpui::ActionView action){escaped=action;check(typed_action::downcast{Payload}(action)!.read()!.value==2,"Accepted report retains selected payload after source release");}!;
        report_owner=report.clone_action()!;
    }
    trace.reports++;
}
fn w::KeyDispatchResult? dispatch(fakes::Fixture* f,n::NamedKeymap* map,input::Key key,ulong now,Trace* trace,input::Kind kind=input::Kind.KEY_DOWN,bool repeat=false)
{
    return ui::window::keys::@dispatch_typed_when{fakes::TargetState}(f.a,f.target,map,{.kind=kind,.key=key,.modifiers=input::CONTROL,.repeat=repeat},now;w::KeyStep step,w::KeyControl control,entity::Context{fakes::TargetState} model,w::Context window)
    {
        b::ScopePath* scopes=mem::new(b::ScopePath);defer mem::free(scopes);control.contexts(scopes)!;check(scopes.count==2,"Consumer receives actual complete scope path");
        if(step.phase==w::KeyPhase.RAW){trace.keys[trace.raw]=step.event.key;trace.kinds[trace.raw++]=step.event.kind;}
        if(step.phase==w::KeyPhase.ACTION){check(!step.action.typed && step.action.action==(ui::Action)42,"Only numeric legacy callback enters generic closure");trace.numeric++;control.stop_propagation()!;}
        if(step.phase==w::KeyPhase.INTERCEPT && trace.intercept_clear)(void)map.clear()!;
    }!;
}
fn w::KeyDispatchResult? expire(fakes::Fixture* f,n::NamedKeymap* map,ulong now,Trace* trace)
{
    return ui::window::keys::@expire_typed_when{fakes::TargetState}(f.a,f.target,map,now;w::KeyStep step,w::KeyControl control,entity::Context{fakes::TargetState} model,w::Context window)
    {if(step.phase==w::KeyPhase.RAW){trace.keys[trace.raw]=step.event.key;trace.kinds[trace.raw++]=step.event.kind;}}!;
}
fn void predicates_candidates_controls()
{
    fakes::Fixture* f=mem::new(fakes::Fixture);defer mem::free(f);f.init();build(f.a);Trace trace;
    gpui::ActionType type=typed_action::declare{Payload}(&f.app,{.name="Payload",.namespace_name="editor",.no_json=true})!!;
    t::Value one=make(type,&trace,1);t::Value two=make(type,&trace,2);n::NamedKeymap* map=mem::new(n::NamedKeymap);defer mem::free(map);trace.map=map;
    w::ActionBinding binding=typed_actions::on_typed_action{fakes::TargetState,Trace*}(f.a,f.target,&trace,&callback)!!;
    b::Stroke[1] key={K};
    (void)map.add_binding(key[..],{.action=two,.condition="Workspace > Editor && mode == insert"})!!;
    (void)map.add_binding(key[..],{.action=one,.condition="Workspace",.source=100})!!;
    check(dispatch(f,map,input::Key.K,0,&trace)!!.commands==1 && trace.values[0]==2,"Descendant predicate depth beats newer ancestor binding");
    (void)map.clear()!!;
    (void)map.add_binding(key[..],{.action=one,.condition="Editor && mode == insert"})!!;
    (void)map.add_binding(key[..],{.action=two,.condition="Editor && mode == insert"})!!;
    n::ResolvedKeymap* manual=mem::new(n::ResolvedKeymap);defer mem::free(manual);b::ScopePath* scopes=mem::new(b::ScopePath);defer mem::free(scopes);
    w::access(f.a)!!.tree.key_scopes(w::access(f.a)!!.tree.focused()!!,scopes)!!;map.resolve(scopes,manual)!!;
    check(@fault_is(ui::window::keys::@dispatch_typed{fakes::TargetState}(f.a,f.target,&manual.map,{.kind=input::Kind.KEY_DOWN,.key=input::Key.K,.modifiers=input::CONTROL},1;w::KeyStep step,w::KeyControl control,entity::Context{fakes::TargetState} model,w::Context window){},b::INVALID_MAP),"Direct physical typed API still rejects ordered named snapshots without scoped attachment");manual.release()!!;
    uint calls=trace.calls;trace.accept=1;check(dispatch(f,map,input::Key.K,1,&trace)!!.commands==1 && trace.values[calls]==2 && trace.values[trace.calls-1]==1,"Unaccepted newest payload advances ordered typed candidates to accepting older payload");trace.accept=0;
    (void)map.add_unbind(key[..],"editor::Payload","Editor")!!;calls=trace.calls;
    check(dispatch(f,map,input::Key.K,2,&trace)!!.commands==0 && trace.calls==calls,"Canonical Unbind suppresses all unequal typed payloads through Window attachment");
    (void)map.clear()!!;(void)map.add_binding(key[..],{.action=two,.condition="Editor",.source=0})!!;
    (void)map.add_no_action(key[..],"Editor",1)!!;
    check(dispatch(f,map,input::Key.K,3,&trace)!!.commands==1 && trace.values[trace.calls-1]==2,"Stronger source binding wins over later weaker source NO_ACTION");
    (void)map.add_no_action(key[..],"Editor",0)!!;calls=trace.calls;
    check(dispatch(f,map,input::Key.K,4,&trace)!!.commands==0 && trace.calls==calls,"Later same-source NO_ACTION suppresses typed dispatch");
    (void)map.clear()!!;(void)map.add_binding(key[..],{.action=t::legacy((ui::Action)42)!!,.condition="Workspace && enabled"})!!;
    check(dispatch(f,map,input::Key.K,5,&trace)!!.commands==1 && trace.numeric==1,"Legacy payload follows real numeric action route without private ID leakage");
    (void)map.clear()!!;(void)map.add_binding(key[..],{.action=two,.condition="Editor && mode == normal"})!!;calls=trace.calls;
    check(dispatch(f,map,input::Key.K,6,&trace)!!.commands==0 && trace.calls==calls,"Nonmatching named value remains inactive at identical numeric depth");
    trace.intercept_clear=true;check(@fault_is(dispatch(f,map,input::Key.K,7,&trace),b::INVALID_MAP) && !w::access(f.a)!!.key_dispatch,"Source mutation during interception rejects stale source authority and unwinds consumer");trace.intercept_clear=false;
    (void)map.add_binding(key[..],{.action=one,.condition="Editor"})!!;(void)map.add_binding(key[..],{.action=two,.condition="Editor"})!!;
    trace.clear=true;trace.propagate=true;
    check(@fault_is(dispatch(f,map,input::Key.K,8,&trace),b::INVALID_MAP) && !w::access(f.a)!!.key_dispatch,"Propagated callback source mutation rejects advancement under stale authority while releasing pins");trace.clear=false;trace.propagate=false;
    map.release()!!;one.release()!!;two.release()!!;binding.cancel()!!;f.close();
}
fn void rematch_identity_and_packets()
{
    fakes::Fixture* f=mem::new(fakes::Fixture);defer mem::free(f);f.init();build(f.a);Trace trace;
    gpui::ActionType type=typed_action::declare{Payload}(&f.app,{.name="Payload",.no_json=true})!!;
    t::Value one=make(type,&trace,1);t::Value two=make(type,&trace,2);n::NamedKeymap* map=mem::new(n::NamedKeymap);defer mem::free(map);trace.map=map;
    w::ActionBinding binding=typed_actions::on_typed_action{fakes::TargetState,Trace*}(f.a,f.target,&trace,&callback)!!;
    b::Stroke[1] key={K};b::Stroke[3] chord={K,C,D};
    (void)map.add_binding(key[..],{.action=one,.condition="Editor"})!!;(void)map.add_binding(chord[..],{.action=two,.condition="Editor"})!!;
    check(dispatch(f,map,input::Key.K,0,&trace)!!.pending,"Named ambiguous prefix captures real packets");
    gpui::WeakAction old=w::access(f.a)!!.typed_keymap.values[0].typed.downgrade()!!;
    (void)map.replace_at(0,key[..],{.action=two,.condition="Editor"})!!;one.release()!!;
    check(dispatch(f,map,input::Key.K,1,&trace,input::Kind.KEY_DOWN,true)!!.pending,"Ignored repeat preserves old named capture across revision change");
    check(expire(f,map,999,&trace)!!.pending,"Pre-deadline named expiry retains prior pin and deadline");gpui::ActionOwner held=old.upgrade()!!;held.release()!!;
    check(expire(f,map,1000,&trace)!!.commands==1 && trace.values[0]==2 && @fault_is(old.upgrade(),ownership::STALE_HANDLE),"Due expiry rematches replacement payload and retires old pin");
    (void)map.clear()!!;(void)map.add_binding(chord[..],{.action=two,.condition="Editor"})!!;
    (void)dispatch(f,map,input::Key.K,2000,&trace)!!;(void)dispatch(f,map,input::Key.C,2001,&trace)!!;(void)dispatch(f,map,input::Key.K,2002,&trace,input::Kind.KEY_UP)!!;(void)dispatch(f,map,input::Key.C,2003,&trace,input::Kind.KEY_DOWN,true)!!;
    (void)map.clear()!!;uint raw=trace.raw;(void)expire(f,map,3001,&trace)!!;
    check(trace.raw==raw+4 && trace.keys[raw]==input::Key.K && trace.keys[raw+1]==input::Key.C && trace.kinds[raw+2]==input::Kind.KEY_UP && trace.keys[raw+2]==input::Key.K && trace.keys[raw+3]==input::Key.C,"Named rematch preserves down/down/crossing release/repeat packet ordinal");
    (void)map.add_binding(chord[..],{.action=two,.condition="Editor"})!!;(void)dispatch(f,map,input::Key.K,3100,&trace)!!;
    b::Stroke[1] unrelated={{input::Key.F5,input::CONTROL}};(void)map.add_binding(unrelated[..],{.action=two,.condition="Editor"})!!;
    check(dispatch(f,map,input::Key.C,3101,&trace)!!.pending && dispatch(f,map,input::Key.D,3102,&trace)!!.commands==1,"Same-source revision rematch preserves named pending domain and completes with fresh strokes");
    (void)dispatch(f,map,input::Key.K,4000,&trace)!!;
    check(w::access(f.a)!!.typed_keymap!=null,"Named pending capture retains map payload");build(f.a,"Editor mode=normal");
    check(!w::access(f.a)!!.typed_keymap && !w::access(f.a)!!.tree.chord_status(4000)!!.count,"Full named value change retires pending capture despite unchanged numeric contexts");build(f.a);
    (void)dispatch(f,map,input::Key.K,5000,&trace)!!;ulong identity=map.identity;map.release()!!;
    (void)map.add_binding(chord[..],{.action=two,.condition="Editor"})!!;check(map.identity!=identity,"Recreated map gets fresh source authority");
    raw=trace.raw;check(expire(f,map,6000,&trace)!!.commands==0 && trace.raw==raw && !w::access(f.a)!!.typed_keymap,"Same-address source recreation cannot dispatch old prefix at coincident revision");
    (void)dispatch(f,map,input::Key.K,7000,&trace)!!;n::NamedKeymap* copy=mem::new(n::NamedKeymap);defer mem::free(copy);
    trace.fail_clone=true;check(@fault_is(map.clone(copy),CLONE_FAILED) && !copy.routing.count && w::access(f.a)!!.typed_keymap!=null,"Failed new map semantic clone leaves prior pending source and destination intact");trace.fail_clone=false;
    n::NamedKeymap* fanout=mem::new(n::NamedKeymap);defer mem::free(fanout);
    for(uint i=0;i<33;i++)(void)fanout.add_binding(key[..],{.action=two,.condition="Editor"})!!;
    (void)fanout.add_unbind(key[..],"Payload","Editor")!!;
    check(@fault_is(dispatch(f,fanout,input::Key.K,7001,&trace),b::CAPACITY) && w::access(f.a)!!.typed_keymap!=null && !w::access(f.a)!!.key_dispatch,"Expanded controls above 64 fail staging without cancelling prior pending source");
    (void)fanout.remove_at(0)!!;
    map.clone(copy)!!;check(expire(f,copy,8000,&trace)!!.commands==0 && !w::access(f.a)!!.typed_keymap,"Explicit clone fresh source identity cancels pending capture rather than stealing it");copy.release()!!;
    uint calls=trace.calls;check(dispatch(f,fanout,input::Key.K,8001,&trace)!!.commands==0 && trace.calls==calls,"Exactly 64 expanded action/control entries retain canonical Unbind behavior");fanout.release()!!;
    map.release()!!;two.release()!!;binding.cancel()!!;f.close();
}
fn void owned_reports()
{
    fakes::Fixture* f=mem::new(fakes::Fixture);defer mem::free(f);f.init();build(f.a);Trace trace;
    gpui::ActionType type=typed_action::declare{Payload}(&f.app,{.name="Payload",.no_json=true})!!;t::Value two=make(type,&trace,2);
    n::NamedKeymap* map=mem::new(n::NamedKeymap);defer mem::free(map);trace.map=map;b::Stroke[1] key={K};(void)map.add_binding(key[..],{.action=two,.condition="Editor"})!!;
    w::ActionBinding binding=typed_actions::on_typed_action{fakes::TargetState,Trace*}(f.a,f.target,&trace,&callback)!!;
    gpui::Subscription report=app_keystroke_observation::observe{Trace*}(&f.app,&trace,&reported)!!;
    trace.clear=true;uint clones=trace.clones;check(dispatch(f,map,input::Key.K,0,&trace)!!.commands==1 && trace.clones==clones+1,"Source attachment pins values; accepted report alone semantically clones");trace.clear=false;
    map.release()!!;two.release()!!;check(f.app.flush()!!==1 && trace.reports==1,"Deferred accepted report survives released named source");
    check(@fault_is(escaped.concrete_type(),ownership::STALE_HANDLE) && @fault_is(escaped_report.info(),gpui::STALE_CONTEXT),"Report and borrowed action authority expire at observer exit");
    gpui::@with_action(report_owner;gpui::ActionView view){check(typed_action::downcast{Payload}(view)!!.read()!!.value==2,"Explicit report owner outlives observer");}!!;report_owner.release()!!;
    report.cancel()!!;binding.cancel()!!;f.close();
}
fn void? host_render(entity::Context{native::Model} model,e::ComposeContext context)
{(void)model.read()!;(void)context.add(e::box((e::Key)3,20).on_typed_action(Payload).on_click((ui::Action)42))!;}
fn void? host_callback(action_capture::View{Trace*} capture,gpui::ActionView action,e::ActionEntry entry,w::ActionControl control,entity::Context{native::Model} model,w::Context window)
{Trace* trace=capture.read()!;check(entry.typed && !entry.action,"Host typed callback hides slot ID");trace.values[trace.calls++]=typed_action::downcast{Payload}(action)!.read()!.value;if(trace.fail)return CALLBACK_FAILED~;}
fn void host_tickets(bool logical=false)
{
    gpui::App* app=mem::new(gpui::App);defer mem::free(app);app.init()!!;entity::Store{native::Model} store;store.init(app)!!;ui::views::Registry views;views.init(app)!!;
    entity::Entity{native::Model} model=store.new({12})!!;entity::Entity{native::Model} root_model=model.clone()!!;ui::view::View{native::Model} root=ui::view::adopt{native::Model}(app,&root_model,&host_render)!!;
    ui::views::AnyView erased=ui::view::erase{native::Model}(&views,&root)!!;host::Host desktop;native::Trace* driver=mem::new(native::Trace);defer mem::free(driver);driver.host=&desktop;
    host::init_driver(&desktop,app,native::ops(driver))!!;w::AnyWindowHandle window=desktop.open(&erased,"Named typed keys",100,80)!!;
    host::RoutedBatch* batch=mem::new(host::RoutedBatch);defer mem::free(batch);(void)desktop.next(batch,false)!!;e::Key[3] path={(e::Key)1,(e::Key)2,(e::Key)3};w::access(window)!!.tree.focus(window.find(path[..])!!)!!;
    Trace trace;gpui::ActionType type=typed_action::declare{Payload}(app,{.name="Payload",.no_json=true})!!;t::Value two=make(type,&trace,2);n::NamedKeymap* map=mem::new(n::NamedKeymap);defer mem::free(map);
    if(logical)
    {
        input::keyboard::Snapshot* snapshot=mem::new(input::keyboard::Snapshot);defer mem::free(snapshot);
        input::keyboard::Entry[1] labels={{.key=input::Key.DIGIT_2,.plain=input::keyboard::label("é")!!,.shifted=input::keyboard::label("2")!!}};
        input::keyboard::snapshot("0000040c",labels[..],snapshot)!!;(void)map.set_keyboard(snapshot)!!;
        (void)map.add_logical_binding("ctrl-2",{.action=two},platform::OperatingSystem.WINDOWS)!!;
    }
    else{b::Stroke[1] key={{input::Key.F5,input::CONTROL}};(void)map.add_binding(key[..],{.action=two})!!;}
    w::ActionBinding binding=typed_actions::on_typed_action{native::Model,Trace*}(window,model,&trace,&host_callback)!!;native::Terminal* terminal=&driver.terminals[0];
    terminal.events[0]={.kind=input::Kind.KEY_DOWN,.key=input::Key.F5,.modifiers=input::CONTROL,.key_ticket={1,1}};
    if(logical){terminal.events[0].key=input::Key.DIGIT_2;terminal.events[0].modifiers|=input::SHIFT;terminal.events[0].key_text=input::key_text(input::KeyTextMode.PREVIEW,"2")!!;}
    terminal.count=1;(void)desktop.next(batch,false)!!;
    w::KeyDispatchResult result=gpui::desktop::keys::@dispatch_typed_when{native::Model}(&desktop,batch,0,model,map,0;w::KeyStep step,w::KeyControl control,entity::Context{native::Model} context,w::Context current){}!!;
    check(result.commands==1 && result.consumed && trace.values[0]==2 && driver.keys==1,"Host routed fake ticket dispatches named payload and settles consumed once");
    check(@fault_is(gpui::desktop::keys::@dispatch_typed_when{native::Model}(&desktop,batch,0,model,map,1;w::KeyStep step,w::KeyControl control,entity::Context{native::Model} context,w::Context current){},input::STALE_KEY) && trace.calls==1,"Duplicate named Host ticket cannot invoke callback twice");
    terminal.events[0].key_ticket={1,2};terminal.count=1;(void)desktop.next(batch,false)!!;terminal.fail_key=true;
    check(@fault_is(gpui::desktop::keys::@dispatch_typed_when{native::Model}(&desktop,batch,0,model,map,2;w::KeyStep step,w::KeyControl control,entity::Context{native::Model} context,w::Context current){},native::KEY_FAILED) && trace.calls==2,"Named payload delivers once before native send failure");
    terminal.fail_key=false;desktop.retry_key_decision(window)!!;check(driver.keys==2 && trace.calls==2,"Host decision retry never reruns named payload");
    check(gpui::desktop::keys::@expire_typed_when{native::Model}(&desktop,window,model,map,3;w::KeyStep step,w::KeyControl control,entity::Context{native::Model} context,w::Context current){}!!.commands==0,"Host named expiry uses existing scoped consumer without fabricated ticket");
    map.release()!!;two.release()!!;binding.cancel()!!;desktop.close()!!;views.close()!!;model.release()!!;store.close()!!;app.close()!!;
}
fn void run(){predicates_candidates_controls();rematch_identity_and_packets();owned_reports();host_tickets();host_tickets(true);io::printn("Typed named Window/Host attachment checks passed");}
