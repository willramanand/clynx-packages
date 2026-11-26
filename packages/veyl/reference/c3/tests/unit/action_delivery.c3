module action_delivery_checks;
import gpui @public,gpui::typed_action,gpui::typed_app_action,gpui::app_action_capture,gpui::app_action_values;
import gpui::entity,ui,ui::windows @public,ui::elements @public,ui::window::typed_actions,ui::window::actions,ui::window::action_capture;
import window_observation_checks @public,active_window_checks,ownership,std::io,libc;
alias w=module ui::windows;alias e=module ui::elements;alias fakes=module window_observation_checks;
struct Trace {uint clones,drops,calls,globals;long last;bool propagate,cancel,fail,remove,fail_clone;uint[32] handlers;gpui::ActionOwner* release_owner;}
struct Data {String text;long value;Trace* trace;}
struct Other {long value;}
fn bool Data.equals(self,Data other)=>self.text==other.text && self.value==other.value;
fn Data? Data.clone(self){if(self.trace.fail_clone)return DELIVERY_FAILED~;self.trace.clones++;return {self.text.copy(mem),self.value,self.trace};}
fn void Data.dispose(&self){self.trace.drops++;mem::free(self.text);*self={};}
fn bool Other.equals(self,Other other)=>self.value==other.value;
excuse {DELIVERY_FAILED}
gpui::ActionView escaped;w::ActionBinding binding;gpui::Subscription subscription;
gpui::AppActionControl escaped_control;app_action_capture::View{Trace*} escaped_capture;
fn void check(bool value,String message){if(!value){io::eprintfn("TYPED ACTION DELIVERY FAILED: %s",message);libc::exit(1);}}
macro bool @fault_is(#expression,fault expected){if(catch error=#expression)return error==expected;return false;}
fn gpui::ActionOwner make(gpui::ActionType type,Trace* trace,long value)
{Data data={"payload".copy(mem),value,trace};return typed_action::adopt{Data}(type,&data)!!;}
fn void? callback(action_capture::View{Trace*} capture,gpui::ActionView action,e::ActionEntry entry,w::ActionControl control,entity::Context{fakes::TargetState} model,w::Context window)
{
    Trace* trace=capture.read()!;escaped=action;
    Data value=typed_action::downcast{Data}(action)!.clone_owned()!;defer value.dispose();
    check(@fault_is(typed_action::downcast{Other}(action),gpui::ACTION_TYPE_MISMATCH),"Wrong payload downcast rejects during delivery");
    trace.handlers[trace.calls++]=entry.handler.slot;trace.last=value.value;
    fakes::TargetState state=model.read()!;state.last+=(uint)value.value;state.marker=entry.handler.slot;model.set(state)!;
    if(trace.cancel){binding.cancel()!;(void)capture.read()!;check(action.concrete_type()! == Data,"Action remains pinned through self cancellation");}
    if(trace.remove)window.remove_window()!;
    if(trace.propagate)control.propagate()!;
    if(trace.fail)return DELIVERY_FAILED~;
}
fn void? legacy_callback(action_capture::View{Trace*} capture,e::ActionEntry entry,w::ActionControl control,entity::Context{fakes::TargetState} model,w::Context window)
{capture.read()!.calls++;check(!entry.typed && entry.action==(ui::Action)1,"Numeric callback receives only its legacy action tag");}
fn void? global_callback(app_action_capture::View{Trace*} capture,gpui::ActionView action,app_action_values::View event,gpui::AppActionControl control,gpui::App* app)
{
    Trace* trace=capture.read()!;trace.globals++;escaped=action;escaped_control=control;escaped_capture=capture;
    if(!event.has_window()!)check(@fault_is(event.window(),gpui::APP_ACTION_NO_WINDOW),"App-only typed callback has no fabricated Window context");
    if(trace.release_owner){trace.release_owner.release()!;trace.release_owner=null;}
    Data value=typed_action::downcast{Data}(action)!.clone_owned()!;defer value.dispose();trace.last=value.value;
    check(@fault_is(app.dispatch_global_typed_action((gpui::ActionOwner){}),gpui::APP_ACTION_BUSY),"Nested global delivery rejects before payload access");
    if(trace.cancel){subscription.cancel()!;(void)capture.read()!;check(action.concrete_type()! == Data,"Global self cancellation preserves current action view");}
    if(trace.fail)return DELIVERY_FAILED~;
}
fn void build(w::AnyWindowHandle window,gpui::FocusHandle first,gpui::FocusHandle second)
{
    e::Tree* tree=&w::access(window)!!.tree;
    tree.@frame({0,0,100,100},e::box((e::Key)1,0).column(0,0).on_typed_action(Data).on_action((ui::Action)1);e::Frame frame)
    {
        (void)frame.add(frame.root()!!,e::box((e::Key)2,20).track_focus(first).on_typed_action(Data))!!;
        (void)frame.add(frame.root()!!,e::box((e::Key)3,20).track_focus(second).on_typed_action(Data))!!;
        frame.layout()!!;frame.prepaint()!!;frame.paint()!!;frame.commit()!!;
    }!!;
}
fn void globals()
{
    gpui::App* app=mem::new(gpui::App);defer mem::free(app);app.init()!!;Trace trace;
    gpui::ActionType type=typed_action::declare{Data}(app,{.name="Data",.no_json=true,.no_register=true})!!;
    subscription=typed_app_action::on_typed_action{Trace*}(app,Data,&trace,&global_callback)!!;
    check(app.has_global_typed_action(Data)!! && !app.has_global_action((ui::Action)1)!! && app.is_typed_action_available(Data)!!,"Availability matches concrete listener independently of registry names and numeric compatibility");
    gpui::ActionOwner action=make(type,&trace,7);app.dispatch_typed_action(action)!!;
    check(trace.globals==1 && trace.last==7 && trace.clones==1,"No-Window App delivery borrows original and callback explicitly clones payload");
    check(@fault_is(escaped.concrete_type(),ownership::STALE_HANDLE),"Global action view expires on callback exit");
    check(@fault_is(escaped_control.propagate(),gpui::STALE_APP_ACTION) && @fault_is(escaped_capture.read(),gpui::STALE_APP_ACTION),"App-only control and independent capture scopes expire after callback");
    gpui::App* foreign=mem::new(gpui::App);foreign.init()!!;
    check(@fault_is(foreign.dispatch_typed_action(action),gpui::WRONG_APP) && @fault_is(foreign.dispatch_global_typed_action(action),gpui::WRONG_APP),"Foreign App rejects typed owner before routing or global callback");
    foreign.close()!!;mem::free(foreign);
    trace.cancel=true;check(!app.dispatch_global_typed_action(action)!! && trace.globals==2,"Global self cancellation preserves propagation default");trace.cancel=false;
    check(!app.has_global_typed_action(Data)!!,"Self cancelled global handler is unavailable");
    subscription=typed_app_action::on_typed_action{Trace*}(app,Data,&trace,&global_callback)!!;
    trace.fail=true;check(@fault_is(app.dispatch_global_typed_action(action),DELIVERY_FAILED) && !app.action_state.frame,"Global fault unwinds frame and checked borrow");trace.fail=false;
    trace.release_owner=&action;(void)app.dispatch_global_typed_action(action)!!;
    check(!action.app,"Dispatch pin protects borrowed action when callback releases caller owner");
    subscription.cancel()!!;check(trace.drops==trace.clones+1,"Global payload and explicit clones release once");app.close()!!;
}
fn void windows()
{
    fakes::Fixture* f=mem::new(fakes::Fixture);defer mem::free(f);f.init();Trace trace;
    gpui::ActionType type=typed_action::declare{Data}(&f.app,{.name="Data",.deprecated_aliases={"OldData"},.no_json=true})!!;
    gpui::FocusHandle first=f.app.focus_handle()!!;gpui::FocusHandle second=f.app.focus_handle()!!;build(f.a,first,second);f.a.focus(first)!!;
    binding=typed_actions::on_typed_action{fakes::TargetState,Trace*}(f.a,f.target,&trace,&callback)!!;
    subscription=typed_app_action::on_typed_action{Trace*}(&f.app,Data,&trace,&global_callback)!!;
    gpui::ActionOwner a=make(f.app.action_type_by_name("OldData")!!,&trace,3);gpui::ActionOwner b=make(type,&trace,9);
    gpui::App* foreign=mem::new(gpui::App);foreign.init()!!;Trace foreign_trace;
    gpui::ActionType foreign_type=typed_action::declare{Data}(foreign,{.name="Data",.no_json=true})!!;
    gpui::ActionOwner foreign_action=make(foreign_type,&foreign_trace,90);uint queued=f.app.effect_count;
    check(@fault_is(f.a.dispatch_typed_action(foreign_action),gpui::WRONG_APP) && @fault_is(f.a.adopt_typed_action(&foreign_action),gpui::WRONG_APP) && foreign_action.app && !foreign_trace.clones && f.app.effect_count==queued,"Foreign same-concrete-type Window dispatch rejects without clone, publication or ownership transfer");
    foreign_action.release()!!;foreign.close()!!;mem::free(foreign);
    check(f.a.is_typed_action_available(Data)!! && !f.a.is_typed_action_available(Other)!!,"Window availability uses type only");
    gpui::Deferred first_request=f.a.dispatch_typed_action(a)!!;a.release()!!;f.a.focus(second)!!;
    (void)f.a.dispatch_typed_action(b)!!;b.release()!!;
    check(!trace.calls,"Typed Window requests defer actual callbacks");
    (void)f.app.flush()!!;check(trace.calls==2 && trace.last==9 && f.target.read(&f.app)!!.last==12,"Distinct same-type queued payloads reach typed callback after caller release");
    e::Key[2] path={(e::Key)1,(e::Key)3};e::Key[2] first_path={(e::Key)1,(e::Key)2};
    check(trace.handlers[0]==f.a.find(first_path[..])!!.slot && trace.handlers[1]==f.a.find(path[..])!!.slot,"Each request retains its captured focus identity");
    check(@fault_is(escaped.concrete_type(),ownership::STALE_HANDLE),"Window action view expires after callback");
    a=make(type,&trace,5);trace.propagate=true;(void)f.a.dispatch_typed_action(a)!!;(void)f.app.flush()!!;
    check(trace.calls==4 && trace.globals==1 && trace.last==5,"Typed capture and bubble route propagates into matching App subscriber");trace.propagate=false;
    trace.fail_clone=true;uint effects=f.app.effect_count;
    check(@fault_is(f.a.dispatch_typed_action(a),DELIVERY_FAILED) && f.app.effect_count==effects && a.app,"Semantic clone fault publishes no deferred request and retains caller owner");trace.fail_clone=false;
    gpui::Deferred[gpui::LIMIT] full;
    foreach(&request:full)*request=f.a.dispatch_typed_action(a)!!;
    uint rollback_drops=trace.drops;
    check(@fault_is(f.a.dispatch_typed_action(a),gpui::CAPACITY) && trace.drops==rollback_drops+1 && a.app,"Full deferred queue rolls back new semantic clone without taking caller owner");
    foreach(&request:full)request.cancel()!!;(void)f.app.flush()!!;
    gpui::Deferred cancelled=f.a.dispatch_typed_action(a)!!;uint before=trace.drops;cancelled.cancel()!!;check(trace.drops==before+1,"Cancelling pending typed request drops its semantic snapshot once");(void)f.app.flush()!!;
    trace.fail=true;gpui::Deferred failed=f.a.dispatch_typed_action(a)!!;check(@fault_is(f.app.flush(),DELIVERY_FAILED) && failed.status()!!.phase==gpui::DeferredPhase.FAILED && !w::access(f.a)!!.action_dispatch,"Callback fault retires queued payload and dispatch frame");trace.fail=false;
    trace.cancel=true;(void)f.a.dispatch_typed_action(a)!!;(void)f.app.flush()!!;trace.cancel=false;
    check(!w::access(f.a)!!.typed_action_consumer,"Self cancelled typed bridge retires after checked callback");
    check(@fault_is(f.a.adopt_typed_action(&a),w::MISSING_ACTION_CONSUMER) && a.app,"Failed adoption preserves caller owner");
    binding=typed_actions::on_typed_action{fakes::TargetState,Trace*}(f.a,f.target,&trace,&callback)!!;
    gpui::Deferred adopted=f.a.adopt_typed_action(&a)!!;check(!a.app,"Successful deferred adoption clears caller owner");
    uint calls=trace.calls;uint global_calls=trace.globals;f.a.remove()!!;(void)f.app.flush()!!;
    check(trace.calls==calls && trace.globals==global_calls,"Removed request generation cancels typed route and App bubble");
    build(f.b,first,second);binding=typed_actions::on_typed_action{fakes::TargetState,Trace*}(f.b,f.target,&trace,&callback)!!;
    trace.remove=true;a=make(type,&trace,2);(void)f.b.dispatch_typed_action(a)!!;a.release()!!;(void)f.app.flush()!!;
    check(trace.calls==calls+1 && trace.globals==global_calls && @fault_is(f.b.info(),w::STALE_WINDOW),"Window removal inside callback keeps scoped payload valid and retires queued owner afterwards");
    first.release()!!;second.release()!!;subscription.cancel()!!;check(trace.drops==trace.clones+4,"All action payloads and snapshots release exactly once");f.close();
}
fn void? native_callback(action_capture::View{Trace*} capture,gpui::ActionView action,e::ActionEntry entry,w::ActionControl control,entity::Context{active_window_checks::Model} model,w::Context window)
{
    Trace* trace=capture.read()!;Data value=typed_action::downcast{Data}(action)!.clone_owned()!;defer value.dispose();
    trace.calls++;active_window_checks::Model state=model.read()!;state.value+=(uint)value.value;model.set(state)!;
}
fn void native_selection()
{
    active_window_checks::Fixture* f=mem::new(active_window_checks::Fixture);defer mem::free(f);f.init();Trace trace;
    gpui::ActionType type=typed_action::declare{Data}(&f.app,{.name="Data",.no_json=true})!!;
    build(f.a,f.a_focus,f.b_focus);build(f.b,f.a_focus,f.b_focus);
    w::ActionBinding a_binding=typed_actions::on_typed_action{active_window_checks::Model,Trace*}(f.a,f.a_model,&trace,&native_callback)!!;
    w::ActionBinding b_binding=typed_actions::on_typed_action{active_window_checks::Model,Trace*}(f.b,f.b_model,&trace,&native_callback)!!;
    subscription=typed_app_action::on_typed_action{Trace*}(&f.app,Data,&trace,&global_callback)!!;
    gpui::ActionOwner action=make(type,&trace,13);
    f.fake.terminals[0].active=true;f.app.dispatch_typed_action(action)!!;
    f.fake.terminals[0].active=false;f.fake.terminals[1].active=true;action.release()!!;
    (void)f.app.flush()!!;
    check(f.a_model.read(&f.app)!!.value==13 && f.b_model.read(&f.app)!!.value==0 && !trace.globals,"Native active Window is selected at request time and queued clone survives caller release");
    action=make(type,&trace,17);f.fake.fail=true;
    check(@fault_is(f.app.dispatch_typed_action(action),active_window_checks::QUERY_FAILED) && !trace.globals,"Native query failure never redirects typed action to global handlers");f.fake.fail=false;
    f.b.@update(&f.app;w::Context context)
    {check(@fault_is(f.app.dispatch_typed_action(action),w::WINDOW_BUSY) && !trace.globals,"Busy selected native Window admission does not redirect globally");}!!;
    f.fake.terminals[1].active=false;f.app.dispatch_typed_action(action)!!;
    check(trace.globals==1 && trace.last==17,"No native active Window dispatches real typed payload synchronously to App");
    action.release()!!;subscription.cancel()!!;a_binding.cancel()!!;b_binding.cancel()!!;
    check(trace.drops==trace.clones+2,"Native selection and failed requests release every payload once");f.close();
}
fn void queued_close()
{
    fakes::Fixture* f=mem::new(fakes::Fixture);defer mem::free(f);f.init();Trace trace;
    gpui::ActionType type=typed_action::declare{Data}(&f.app,{.name="Data",.no_json=true})!!;
    gpui::ActionOwner action=make(type,&trace,1);
    (void)f.a.render()!!;
    // The unrelated committed tree has no typed listeners; only request lifetime matters.
    (void)f.a.dispatch_typed_action(action)!!;action.release()!!;
    f.app.cancel_subscriptions()!!;f.windows.remove_all()!!;f.windows.close()!!;f.erased.close()!!;
    f.source.release()!!;f.target.release()!!;f.roots.close()!!;f.targets.close()!!;f.sources.close()!!;
    check(@fault_is(f.app.close(),ownership::OWNERS_REMAIN) && !f.app.closed,"Queued action is an explicit App resource and close refuses it before teardown");
    f.app.discard_deferred()!!;check(trace.drops==2 && trace.clones==1,"Explicit discard retires queued payload before App close");f.app.close()!!;
}
fn void coexistence()
{
    fakes::Fixture* f=mem::new(fakes::Fixture);defer mem::free(f);f.init();Trace typed_trace;Trace numeric_trace;
    gpui::ActionType type=typed_action::declare{Data}(&f.app,{.name="Data",.no_json=true})!!;
    gpui::FocusHandle first=f.app.focus_handle()!!;gpui::FocusHandle second=f.app.focus_handle()!!;build(f.a,first,second);
    binding=typed_actions::on_typed_action{fakes::TargetState,Trace*}(f.a,f.target,&typed_trace,&callback)!!;
    w::ActionBinding numeric=actions::on_action{fakes::TargetState,Trace*}(f.a,f.target,&numeric_trace,&legacy_callback)!!;
    w::ActionBinding stale_typed=binding;
    w::ActionBinding wrong_tag=binding;wrong_tag.typed=false;
    check(@fault_is(wrong_tag.cancel(),w::STALE_ACTION_BINDING) && w::access(f.a)!!.action_consumer,"Binding tag mismatch cannot cancel numeric consumer with typed generation");
    gpui::ActionOwner action=make(type,&typed_trace,1);
    (void)f.a.dispatch_action((ui::Action)1)!!;(void)f.a.dispatch_typed_action(action)!!;(void)f.app.flush()!!;
    check(numeric_trace.calls==1 && typed_trace.calls==1,"One Window independently delivers numeric and typed handlers");
    binding.cancel()!!;(void)f.a.dispatch_action((ui::Action)1)!!;(void)f.app.flush()!!;
    check(numeric_trace.calls==2 && w::access(f.a)!!.action_consumer && !w::access(f.a)!!.typed_action_consumer,"Cancelling typed consumer leaves numeric consumer installed");
    binding=typed_actions::on_typed_action{fakes::TargetState,Trace*}(f.a,f.target,&typed_trace,&callback)!!;
    check(@fault_is(stale_typed.cancel(),w::STALE_ACTION_BINDING),"Stale typed binding cannot cancel replacement generation");
    numeric.cancel()!!;(void)f.a.dispatch_typed_action(action)!!;(void)f.app.flush()!!;
    check(typed_trace.calls==2 && !w::access(f.a)!!.action_consumer && w::access(f.a)!!.typed_action_consumer,"Cancelling numeric consumer leaves typed consumer installed");
    action.release()!!;binding.cancel()!!;first.release()!!;second.release()!!;
    check(typed_trace.drops==typed_trace.clones+1,"Coexisting handlers retain explicit payload ownership");f.close();
}
fn void run(){globals();windows();native_selection();queued_close();coexistence();io::printfn("Typed action delivery checks passed");}
