// V292: real typed action consumers selected by private fake native services.
module active_window_checks;
import gpui @public,gpui::desktop @public,gpui::entity,gpui::app_action,gpui::app_action_values,gpui::app_action_capture;
import ui,ui::windows @public,ui::elements @public,ui::view,ui::views,ui::window::actions,ui::window::action_capture;
import platform::desktop @public,platform::windowing @public,platform::wake @public,input,gpu,ownership,std::io,libc;
alias w=module ui::windows;alias e=module ui::elements;alias host=module gpui::desktop;alias native=module platform::desktop;alias controls=module platform::windowing;
excuse {QUERY_FAILED,ACTION_FAILED}
fn void check(bool value,String message){if(!value){io::eprintfn("ACTIVE WINDOW V292 FAILED: %s",message);libc::exit(1);}}
macro bool @fault_is(#expression,fault expected){if(catch error=#expression)return error==expected;return false;}
struct Terminal {uint index;bool active,closed;}
struct Fake
{
    gpui::App* app;host::Host* owner;host::Host* peer;w::AnyWindowHandle current;
    Terminal[8] terminals;uint opened,closed,queries,keys;bool fail,invalid,reenter,poll_dispatch,action_fail;
    uint globals;uint[16] order;
}
struct Model {uint value;gpui::WeakFocusHandle focus;}
struct Payload {Fake* fake;uint marker;}
struct Fixture
{
    gpui::App app;gpui::entity::Store{Model} store;gpui::entity::Entity{Model} a_model,b_model;
    ui::views::Registry views;host::Host desktop,peer;Fake fake,peer_fake;
    w::AnyWindowHandle a,b;gpui::FocusHandle a_focus,b_focus;host::RoutedBatch batch;
}
fn void*? open(void* user,String title,uint width,uint height)
{Fake* fake=user;uint index=fake.opened++;Terminal* terminal=&fake.terminals[index];*terminal={index,false,false};return terminal;}
fn void close(void* user,void* target)
{Fake* fake=user;Terminal* terminal=target;check(!terminal.closed,"Native target closes once");terminal.closed=true;fake.closed++;}
fn bool? poll(void* user,void* target,input::Batch* output,bool wait,uint timeout,platform::wake::Signal signal)
{
    Fake* fake=user;Terminal* terminal=target;
    if(fake.poll_dispatch){fake.poll_dispatch=false;fake.app.dispatch_action((ui::Action)1)!;}
    *output={.size={100,80}};return !terminal.closed;
}
fn bool? draw(void* user,void* target,gpu::Quad[] quads,char[] text,char[] images)=>true;
fn void? key(void* user,void* target,input::KeyTicket ticket,bool consumed){Fake* fake=user;fake.keys++;}
fn bool? text_input(void* user,void* target,input::TextInput value)=>false;
fn controls::State? query(void* user,void* target)
{
    Fake* fake=user;Terminal* terminal=target;fake.queries++;
    if(fake.reenter)
    {
        fake.reenter=false;
        check(@fault_is(fake.app.active_window(),gpui::ACTIVE_WINDOW_BUSY),"Nested provider query rejects before callbacks");
        check(@fault_is(fake.peer.close(),gpui::ACTIVE_WINDOW_BUSY),"Query protects even another empty Host from detach/free");
        check(@fault_is(fake.owner.close(),host::HOST_BUSY),"Query protects current busy Host teardown");
        check(@fault_is(fake.current.remove(),w::WINDOW_BUSY),"Native query preserves current record lifetime");
        check(@fault_is(fake.app.close(),ownership::OWNERS_REMAIN),"Live providers and registries hold App ownership");
    }
    if(fake.fail)return QUERY_FAILED~;
    controls::State result={.bounds={0,0,100,80},.restore_bounds={0,0,100,80},.dpi=96,.scale=1,.awareness=controls::DpiAwareness.PER_MONITOR_V2,.active=terminal.active};
    if(fake.invalid)result.scale=0;return result;
}
fn native::Driver ops(Fake* fake)=>{.user=fake,.open=&open,.close=&close,.poll=&poll,.draw=&draw,.key=&key,.text=&text_input};
fn void? render(gpui::entity::Context{Model} model,e::ComposeContext builder)
{
    Model value=model.read()!;gpui::FocusHandle focus=value.focus.upgrade()!;defer focus.release()!!;
    (void)builder.add(e::box((e::Key)3,20).track_focus(focus).on_action((ui::Action)1))!;
}
fn void? action(action_capture::View{Payload} capture,e::ActionEntry entry,w::ActionControl control,gpui::entity::Context{Model} model,w::Context window)
{Payload payload=capture.read()!;Model value=model.read()!;value.value+=payload.marker;model.set(value)!;if(payload.fake.action_fail)return ACTION_FAILED~;}
fn void? global_action(app_action_capture::View{Payload} capture,app_action_values::View event,gpui::AppActionControl control,gpui::App* app)
{Payload payload=capture.read()!;check(!event.has_window()!,"No-active fallback has no Window scope");payload.fake.order[payload.fake.globals++]=payload.marker;}
fn w::AnyWindowHandle Fixture.open_model(&self,gpui::entity::Entity{Model} model,host::Host* owner=null)
{
    gpui::entity::Entity{Model} copy=model.clone()!!;
    ui::view::View{Model} root=ui::view::adopt{Model}(&self.app,&copy,&render)!!;
    ui::views::AnyView erased=ui::view::erase{Model}(&self.views,&root)!!;
    if(!owner)owner=&self.desktop;return owner.open(&erased,"Active",100,80)!!;
}
fn void Fixture.init(&self)
{
    self.app.init()!!;self.store.init(&self.app)!!;self.views.init(&self.app)!!;
    self.a_focus=self.app.focus_handle()!!;self.b_focus=self.app.focus_handle()!!;
    self.a_model=self.store.new({0,self.a_focus.downgrade()!!})!!;self.b_model=self.store.new({0,self.b_focus.downgrade()!!})!!;
    self.fake.app=&self.app;self.fake.owner=&self.desktop;self.fake.peer=&self.peer;
    self.peer_fake.app=&self.app;self.peer_fake.owner=&self.peer;self.peer_fake.peer=&self.desktop;
    host::init_driver(&self.desktop,&self.app,ops(&self.fake),{.query=&query})!!;
    host::init_driver(&self.peer,&self.app,ops(&self.peer_fake))!!;
    check(!self.app.active_window()!!.present && !self.fake.queries,"Empty Hosts need no native query support");
    self.a=self.open_model(self.a_model);self.b=self.open_model(self.b_model);
    (void)self.desktop.next(&self.batch,false)!!;(void)self.desktop.next(&self.batch,false)!!;
    self.a.focus(self.a_focus)!!;self.b.focus(self.b_focus)!!;
}
fn void Fixture.close(&self)
{
    self.peer.close()!!;self.desktop.close()!!;self.views.close()!!;self.a_model.release()!!;self.b_model.release()!!;self.store.close()!!;
    self.a_focus.release()!!;self.b_focus.release()!!;self.app.close()!!;
}
fn void run()
{
    Fixture* f=mem::new(Fixture);defer mem::free(f);f.init();
    host::Host rejected;
    ulong serial=f.app.window_lifecycle.active_provider_serial;
    f.app.window_lifecycle.active_provider_serial=ulong::max;
    check(@fault_is(host::init_driver(&rejected,&f.app,ops(&f.fake)),gpui::GENERATION_EXHAUSTED) && !rejected.anchor && !rejected.windows.anchor,"Provider generation exhaustion rejects constructor before registry admission");
    f.app.window_lifecycle.active_provider_serial=serial;
    uint resources=f.app.live_resources;f.app.live_resources=uint::max-1;
    check(@fault_is(host::init_driver(&rejected,&f.app,ops(&f.fake)),gpui::CAPACITY) && !rejected.anchor && !rejected.windows.anchor,"Both explicit resource admissions preflight before Host constructor mutation");f.app.live_resources=resources;
    gpui::ActiveWindowProviderToken stale_provider=f.desktop.state.active_provider;stale_provider.generation++;
    check(@fault_is(gpui::active_provider_detach_preflight(stale_provider),gpui::STALE_ACTIVE_PROVIDER),"Provider token checks generation without detaching current registration");
    stale_provider=f.desktop.state.active_provider;stale_provider.identity++;
    check(@fault_is(gpui::active_provider_detach_preflight(stale_provider),gpui::STALE_ACTIVE_PROVIDER),"Provider token checks owning App identity");
    w::ActionBinding a_binding=actions::on_action{Model,Payload}(f.a,f.a_model,{&f.fake,1},&action)!!;
    w::ActionBinding b_binding=actions::on_action{Model,Payload}(f.b,f.b_model,{&f.fake,10},&action)!!;
    gpui::Subscription first=app_action::on_action{Payload}(&f.app,(ui::Action)1,{&f.fake,1},&global_action)!!;
    gpui::Subscription second=app_action::on_action{Payload}(&f.app,(ui::Action)1,{&f.fake,2},&global_action)!!;
    check(!f.app.active_window()!!.present,"Inactive native claims ignore Tree active defaults");
    f.app.dispatch_action((ui::Action)1)!!;
    check(f.fake.globals==2 && f.fake.order[0]==2 && f.fake.order[1]==1 && !f.app.pending_deferred_count,"No active Window invokes newest-first global listeners synchronously with default propagation");
    f.fake.terminals[0].active=true;gpui::ActiveWindow selected=f.app.active_window()!!;
    check(selected.present && selected.window.id.equals(f.a.id),"Native active identity selects checked Window");
    uint queried=f.fake.queries;
    check(@fault_is(f.app.dispatch_action((ui::Action)0),gpui::INVALID_CALLBACK) && @fault_is(f.app.is_action_available((ui::Action)0),gpui::INVALID_CALLBACK) && f.fake.queries==queried,"Action validation precedes native provider queries");
    f.peer.state.services.query=&query;w::AnyWindowHandle peer_window=f.open_model(f.b_model,&f.peer);f.peer_fake.terminals[0].active=true;
    check(@fault_is(f.app.active_window(),gpui::INVALID_ACTIVE_WINDOW),"Ambiguous claims across independent Host providers fail checked selection");peer_window.remove()!!;f.peer.state.services.query=null;
    check(f.app.is_action_available((ui::Action)1)!! && !f.app.is_action_available((ui::Action)2)!! && !f.a_model.read(&f.app)!!.value,"Availability inspects committed path without callbacks");
    f.b.@update(&f.app;w::Context ambient)
    {f.app.dispatch_action((ui::Action)1)!!;check(f.app.active_window()!!.window.id.equals(f.a.id),"Native selection ignores ambient B update scope");}!!;
    f.fake.terminals[0].active=false;f.fake.terminals[1].active=true;(void)f.app.flush()!!;
    check(f.a_model.read(&f.app)!!.value==1 && !f.b_model.read(&f.app)!!.value && f.fake.globals==2,"Queued request captures A before native activation changes to B");
    f.fake.terminals[0].active=true;f.fake.terminals[1].active=false;
    f.a.@update(&f.app;w::Context busy)
    {
        check(@fault_is(f.app.dispatch_action((ui::Action)1),w::WINDOW_BUSY) && f.fake.globals==2,"Busy selected Window admission failure never redirects to globals");
        check(f.app.is_action_available((ui::Action)1)!!,"Global availability survives busy selected Window update");
    }!!;
    first.cancel()!!;second.cancel()!!;
    f.a.@update(&f.app;w::Context busy){check(!f.app.is_action_available((ui::Action)1)!!,"Busy Window query without globals reports unavailable");}!!;
    first=app_action::on_action{Payload}(&f.app,(ui::Action)1,{&f.fake,1},&global_action)!!;
    f.fake.fail=true;
    check(@fault_is(f.app.active_window(),QUERY_FAILED) && @fault_is(f.app.dispatch_action((ui::Action)1),QUERY_FAILED) && f.app.is_action_available((ui::Action)1)!! && !f.app.is_action_available((ui::Action)2)!!,"Native query faults remain checked for dispatch and availability retains globals");
    check(!f.desktop.state.busy && !w::access(f.a)!!.desktop_busy && !f.app.window_lifecycle.active_window_query,"Query fault restores Host, record and global query guards");f.fake.fail=false;
    f.fake.invalid=true;check(@fault_is(f.app.active_window(),controls::INVALID_STATE),"Malformed native claim fails checked validation");f.fake.invalid=false;
    f.fake.terminals[1].active=true;check(@fault_is(f.app.active_window(),gpui::INVALID_ACTIVE_WINDOW),"Ambiguous multiple active claims fail checked selection");f.fake.terminals[1].active=false;
    f.desktop.state.services.query=null;
    check(@fault_is(f.app.active_window(),controls::UNAVAILABLE) && f.app.is_action_available((ui::Action)1)!!,"Nonempty unsupported native service never invents an active Window");f.desktop.state.services.query=&query;
    f.fake.current=f.a;f.fake.reenter=true;f.fake.fail=true;
    check(@fault_is(f.app.active_window(),QUERY_FAILED) && !f.app.window_lifecycle.active_window_query,"Reentrant provider fault restores global query guard");f.fake.fail=false;
    f.fake.reenter=true;(void)f.app.active_window()!!;
    check(!f.desktop.state.busy && !w::access(f.a)!!.desktop_busy && !f.peer.closed,"Provider reentry preserves live Host storage and flags");
    f.desktop.state.busy=true;w::access(f.a)!!.desktop_busy=true;
    check(f.app.active_window()!!.present && f.desktop.state.busy && w::access(f.a)!!.desktop_busy,"Native query preserves preexisting Host and record busy states");
    f.desktop.state.busy=false;w::access(f.a)!!.desktop_busy=false;
    f.desktop.state.cursor=1;f.fake.poll_dispatch=true;(void)f.desktop.next(&f.batch,false)!!;(void)f.app.flush()!!;
    check(f.a_model.read(&f.app)!!.value==2 && !f.desktop.state.busy,"Dispatch inside actual Host poll callback uses private State while Host busy");
    f.fake.action_fail=true;f.app.dispatch_action((ui::Action)1)!!;
    check(@fault_is(f.app.flush(),ACTION_FAILED) && !w::access(f.a)!!.action_dispatch && !w::access(f.a)!!.action_consumer.running,"Deferred actual consumer fault unwinds scopes");f.fake.action_fail=false;
    uint globals=f.fake.globals;f.app.dispatch_action((ui::Action)1)!!;w::AnyWindowHandle stale=f.a;f.a.remove()!!;
    f.a=f.open_model(f.a_model);(void)f.desktop.next(&f.batch,false)!!;(void)f.app.flush()!!;
    check(f.fake.globals==globals && @fault_is(stale.info(),w::STALE_WINDOW),"Removing selected generation cancels queued request without global redirect or replacement delivery");
    f.fake.terminals[0].active=false;f.fake.terminals[2].active=true;
    host::Host copied=f.desktop;gpui::ActiveWindowProviderToken retired_provider=f.desktop.state.active_provider;
    f.app.dispatch_action((ui::Action)2)!!;f.desktop.close()!!;(void)f.app.flush()!!;
    check(@fault_is(copied.close(),host::HOST_MOVED),"Copied Host validates anchor before touching the original freed provider State");
    host::Host replacement;host::init_driver(&replacement,&f.app,ops(&f.fake))!!;
    check(@fault_is(gpui::active_provider_detach_preflight(retired_provider),gpui::STALE_ACTIVE_PROVIDER),"Retired provider token cannot detach replacement slot generation");replacement.close()!!;
    check(!f.app.active_window()!!.present && !f.fake.keys && !f.app.window_lifecycle.keys,"Host teardown detaches provider and queued removed Window cannot fabricate tickets or reports");
    f.peer.close()!!;f.views.close()!!;f.a_model.release()!!;f.b_model.release()!!;f.store.close()!!;f.a_focus.release()!!;f.b_focus.release()!!;f.app.close()!!;
    io::printfn("Native active Window action focused checks passed");
}
