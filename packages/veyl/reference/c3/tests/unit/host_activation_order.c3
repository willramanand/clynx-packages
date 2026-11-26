// Host activation producer ordering with a fake native query. Pinned
// gpui_windows events.rs:844 runs on_active_status_change after synchronous
// input handling (Zed f0d896f2c18a543335eb155f729d36b624695591, Apache-2.0):
// a key routed before FOCUS_OUT in the same batch still resolves while the
// window is active, and dispatched focus plus the Host producer announce each
// activation state once.
module host_activation_order_checks;
import gpui,gpui::desktop @public,gpui::desktop::keys,gpui::entity,gpui::lifecycle_values;
import ui,ui::windows @public,ui::views,ui::view,ui::elements @public,input,input::bindings;
import platform::desktop @public,platform::windowing,desktop_checks @public,std::io,libc;
alias host=module gpui::desktop;alias windows=module ui::windows;alias el=module ui::elements;
alias fake=module desktop_checks;alias entity=module gpui::entity;alias controls=module platform::windowing;
struct Notice {windows::LifecycleKind kind;bool active;}
struct Trace {Notice[16] log;uint count;}
struct Payload {Trace* trace;}
struct Fixture
{
    gpui::App app;entity::Store{fake::Model} store;entity::Entity{fake::Model} model;ui::views::Registry views;host::Host host;
    fake::Trace native;windows::AnyWindowHandle window;host::RoutedBatch batch;ulong serial;uint actions;Trace notices;gpui::Subscription token;
}
bool native_active @private;
fn void check(bool value,String message){if(!value){io::eprintfn("HOST ACTIVATION ORDER FAILED: %s",message);libc::exit(1);}}
fn controls::State? query(void* user,void* target)
{
    (void)user;(void)target;
    return {.bounds={0,0,100,80},.restore_bounds={0,0,100,80},.dpi=96,.scale=1,.awareness=controls::DpiAwareness.PER_MONITOR_V2,.active=native_active};
}
fn void? render(entity::Context{fake::Model} value,el::ComposeContext context)
{(void)value.read()!;(void)context.add(el::box((el::Key)3,30).on_click((ui::Action)1).on_action((ui::Action)1))!;}
fn void? changed(lifecycle_values::View{Payload} capture,windows::LifecycleChange change,entity::Context{fake::Model} model,windows::Context window)
{
    (void)model;(void)window;Payload payload=capture.read()!;Trace* trace=payload.trace;
    check(trace.count<trace.log.len,"Activation log stays bounded");trace.log[trace.count++]={change.kind,change.state.active};
}
fn void Fixture.init(&self)
{
    self.app.init()!!;self.store.init(&self.app)!!;self.views.init(&self.app)!!;
    self.model=self.store.new({12})!!;
    entity::Entity{fake::Model} root_model=self.model.clone()!!;
    ui::view::View{fake::Model} root=ui::view::adopt{fake::Model}(&self.app,&root_model,&render)!!;
    ui::views::AnyView erased=ui::view::erase{fake::Model}(&self.views,&root)!!;
    self.native.host=&self.host;native_active=true;
    host::init_driver(&self.host,&self.app,fake::ops(&self.native),{.query=&query})!!;
    self.window=self.host.open(&erased,"Activation order",100,80)!!;
    check(self.host.next(&self.batch,false)!!==host::Step.INPUT,"Initial fake Host poll");
    el::Key[3] path={(el::Key)1,(el::Key)2,(el::Key)3};windows::access(self.window)!!.tree.focus(self.window.find(path[..])!!)!!;
    windows::VisualOrigin origin=windows::visual_origin(&self.app,self.window)!!;
    self.token=gpui::window_lifecycle_observation::observe_activation{fake::Model,Payload}(&self.app,self.model,origin,{&self.notices},&changed)!!;
}
fn void Fixture.close(&self)
{self.token.cancel()!!;self.host.close()!!;self.views.close()!!;self.model.release()!!;self.store.close()!!;self.app.close()!!;}
// Route one fake native batch; the caller dispatches and flushes.
fn void Fixture.route(&self,input::Event[] events,String message)
{
    fake::Terminal* terminal=&self.native.terminals[0];
    foreach(i,event:events)terminal.events[i]=event;terminal.count=(uint)events.len;
    check(self.host.next(&self.batch,false)!!==host::Step.INPUT && self.batch.input.count==events.len,message);
}
fn void Fixture.dispatch_focus(&self,uint index)
{(void)self.host.dispatch_batch_event(self.window,&self.batch.input,index)!!;}
fn void Fixture.settle(&self)
{self.notices.count=0;(void)self.host.next(&self.batch,false)!!;(void)self.app.flush()!!;}
fn void Fixture.flush(&self){(void)self.app.flush()!!;}
fn windows::KeyDispatchResult? dispatch_key(Fixture* f,input::bindings::Keymap* map)
{
    return keys::@dispatch{fake::Model}(&f.host,&f.batch,0,f.model,map,f.serial;windows::KeyStep step,windows::KeyControl control,entity::Context{fake::Model} model,windows::Context window)
    {
        if(step.phase==windows::KeyPhase.ACTION)f.actions++;
    };
}
fn void key_before_focus_out()
{
    Fixture* f=mem::new(Fixture);defer mem::free(f);f.init();input::bindings::Keymap map;
    (void)map.bind({input::Key.F5,input::CONTROL},(ui::Action)1)!!;
    // Native activation is already lost when the Host queries this batch.
    native_active=false;
    input::Event[2] events={{.kind=input::Kind.KEY_DOWN,.key=input::Key.F5,.modifiers=input::CONTROL,.key_ticket={1,++f.serial}},{.kind=input::Kind.FOCUS_OUT}};
    f.route(events[..],"Fake Host routes [KEY_DOWN, FOCUS_OUT] as one batch");
    (void)dispatch_key(f,&map)!!;
    check(f.actions==1,"Key routed before FOCUS_OUT resolves its binding while the window is still active");
    check(f.window.is_active()!!,"Host leaves activation to the batch's FOCUS_OUT dispatch");
    f.dispatch_focus(1);f.flush();
    check(f.notices.count==1&&!f.notices.log[0].active&&!f.window.is_active()!!,"Dispatched FOCUS_OUT announces inactive once");
    f.settle();check(f.notices.count==0,"Host producer does not repeat the dispatched activation");
    f.close();
}
fn void focus_and_native_divergence()
{
    Fixture* f=mem::new(Fixture);defer mem::free(f);f.init();
    native_active=false;f.settle();
    check(f.notices.count==1&&!f.notices.log[0].active,"Host producer announces native deactivation without focus events");
    native_active=true;input::Event[1] focus_in={{.kind=input::Kind.FOCUS_IN}};
    f.route(focus_in[..],"Fake Host routes FOCUS_IN");f.notices.count=0;f.dispatch_focus(0);f.flush();
    check(f.notices.count==1&&f.notices.log[0].active,"Dispatched FOCUS_IN announces active once");
    // Keyboard focus leaves while native activation stays: dispatch announces
    // inactive, then the next poll reconciles to the native active state.
    input::Event[1] focus_out={{.kind=input::Kind.FOCUS_OUT}};
    f.route(focus_out[..],"Fake Host routes FOCUS_OUT");f.notices.count=0;f.dispatch_focus(0);f.flush();
    check(f.notices.count==1&&!f.notices.log[0].active,"Dispatched FOCUS_OUT announces inactive once");
    f.settle();check(f.notices.count==1&&f.notices.log[0].active,"Next poll reconciles the leftover native activation once");
    native_active=false;f.settle();
    check(f.notices.count==1&&!f.notices.log[0].active,"Native deactivation after divergence announces inactive exactly once");
    f.settle();check(f.notices.count==0,"Settled activation does not repeat");
    f.close();
}
fn void run(){key_before_focus_out();focus_and_native_divergence();io::printn("Host activation order checks passed: key before FOCUS_OUT, shared announced state");}
