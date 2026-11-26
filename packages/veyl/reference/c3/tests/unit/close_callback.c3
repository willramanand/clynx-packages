module close_callback_checks;
import gpui @public,gpui::desktop @public,gpui::entity,ui::windows @public,ui::view,ui::views,ui::window::should_close,ui::window::close_capture;
import desktop_checks @public,platform::desktop @public,platform::windowing,input,std::io,libc;
alias host=module gpui::desktop;alias windows=module ui::windows;alias entity=module gpui::entity;alias fake=module desktop_checks;alias controls=module platform::windowing;
excuse { CALLBACK_FAILED,ACK_FAILED,QUERY_FAILED }
fn void check(bool ok,String message){if(!ok){io::eprintfn("Close callback failure: %s",message);libc::exit(1);}}
macro bool @fault_is(#expression,fault expected){if(catch error=#expression)return error==expected;return false;}
struct Fixture
{
    gpui::App app;entity::Store{fake::Model} store;ui::views::Registry views;
    entity::Entity{fake::Model} root,target;host::Host desktop;fake::Trace trace;windows::AnyWindowHandle window;
    host::RoutedBatch batch;controls::CloseRequest request;windows::CloseBinding binding;
    windows::Context saved_window;close_capture::View{Fixture*} saved_capture;
    uint calls,queries,acks,drops;bool accept,fail_callback,fail_ack,fail_query,cancel,remove,retain_request,native_closed;
}
Fixture* current;
fn controls::State? query(void* user,void* target)
{
    Fixture* f=current;f.queries++;if(f.fail_query)return QUERY_FAILED~;if(f.native_closed)return controls::WINDOW_CLOSED~;
    if(f.window.registry)check(@fault_is(f.window.remove(),windows::WINDOW_BUSY),"Native query cannot retire its borrowed target");
    return {.bounds={0,0,100,80},.restore_bounds={0,0,100,80},.dpi=96,.scale=1,.close_request=f.request};
}
fn void? acknowledge(void* user,void* target,controls::CloseRequest request,bool accept)
{
    Fixture* f=current;
    check(request.window==f.request.window&&request.sequence==f.request.sequence,"Acknowledgement uses exact original native request");
    check(@fault_is(f.window.remove(),windows::WINDOW_BUSY),"Native acknowledgement cannot retire borrowed target");
    if(f.fail_ack)return ACK_FAILED~;
    f.acks++;if(!f.retain_request)f.request={};
}
fn bool? callback(close_capture::View{Fixture*} capture,entity::Context{fake::Model} model,windows::Context window)
{
    Fixture* f=capture.read()!;f.calls++;f.saved_capture=capture;f.saved_window=window;
    check(window.info()!.id.equals(f.window.id)&&model.app()! == &f.app,"Callback receives original retained Window and checked target model");
    check(@fault_is(f.desktop.next(&f.batch,false),host::HOST_BUSY)&&@fault_is(f.window.remove(),windows::WINDOW_BUSY)&&@fault_is(f.window.render(),windows::WINDOW_BUSY),"Host/render/removal reentry remains checked");
    model.set({f.calls})!;window.refresh()!;
    if(f.cancel)f.binding.cancel()!;
    if(f.remove)window.remove_window()!;
    if(f.fail_callback)return CALLBACK_FAILED~;
    return f.accept;
}
fn void Fixture.init(&self)
{
    self.app.init()!!;self.store.init(&self.app)!!;self.views.init(&self.app)!!;
    self.root=self.store.new({12})!!;self.target=self.store.new({0})!!;
    entity::Entity{fake::Model} copy=self.root.clone()!!;
    ui::view::View{fake::Model} root=ui::view::adopt{fake::Model}(&self.app,&copy,&fake::render)!!;
    ui::views::AnyView erased=ui::view::erase{fake::Model}(&self.views,&root)!!;
    self.trace.host=&self.desktop;current=self;host::init_driver(&self.desktop,&self.app,fake::ops(&self.trace),{.query=&query,.close=&acknowledge})!!;
    self.window=self.desktop.open(&erased,"Close callback",100,80)!!;self.trace.current=self.window;current=self;
    (void)self.desktop.next(&self.batch,false)!!;self.queries=0;
}
fn void Fixture.bind(&self)
{self.binding=should_close::on_should_close{fake::Model,Fixture*}(self.window,self.target,self,&callback)!!;}
fn void Fixture.close(&self)
{
    self.desktop.close()!!;if(self.target.store)self.target.release()!!;self.root.release()!!;self.views.close()!!;self.store.close()!!;self.app.close()!!;current=null;
    check(self.trace.opened==self.trace.closed,"Native target closes exactly once");
}
fn void ordinary_and_retry()
{
    Fixture* f=mem::new(Fixture);defer mem::free(f);f.init();
    f.request={1,1};(void)f.desktop.next(&f.batch,false)!!;
    check(!f.calls&&!f.acks&&!windows::access(f.window)!!.close_state,"No callback leaves manual close decisions untouched");
    f.bind();f.retain_request=true;(void)f.desktop.next(&f.batch,false)!!;
    check(f.calls==1&&f.acks==1,"Registered callback refuses current request under retained authority");
    check(@fault_is(f.saved_capture.read(),windows::STALE_WINDOW_SCOPE)&&@fault_is(f.saved_window.app(),windows::STALE_WINDOW_SCOPE),"Saved capture and Window callback scopes expire");
    (void)f.desktop.next(&f.batch,false)!!;check(f.calls==1&&f.acks==1,"Repeated acknowledged request never repeats callback or acknowledgement");
    f.request={1,2};f.fail_ack=true;f.trace.terminals[0].count=1;f.trace.terminals[0].events[0]={.kind=input::Kind.TEXT,.scalar=(input::Scalar)'x'};
    check(@fault_is(f.desktop.next(&f.batch,false),ACK_FAILED)&&f.calls==2&&f.desktop.state.pending_poll,"Failed native acknowledgement retains callback result and held input");
    f.binding.cancel()!!;f.fail_ack=false;f.retain_request=false;
    check(f.desktop.next(&f.batch,false)!!==host::Step.INPUT&&f.batch.input.storage[0].scalar==(input::Scalar)'x'&&f.calls==2&&f.acks==2,"Cancellation retains saved decision retry and publishes held input once");
    f.bind();f.request={1,3};f.accept=true;
    check(f.desktop.next(&f.batch,false)!!==host::Step.CLOSED&&f.calls==3&&f.acks==3,"Accepted request retires retained and native Window after callback authority unwinds");
    check(@fault_is(f.binding.cancel(),windows::STALE_WINDOW),"Removed Window revokes binding authority");f.close();
}
fn void faults_and_weak_target()
{
    Fixture* f=mem::new(Fixture);defer mem::free(f);f.init();f.bind();f.request={1,1};f.fail_query=true;
    check(@fault_is(f.desktop.next(&f.batch,false),QUERY_FAILED)&&!f.calls&&!f.acks,"Native query fault runs no user code and preserves retry");
    f.fail_query=false;f.fail_callback=true;f.fail_ack=true;
    check(@fault_is(f.desktop.next(&f.batch,false),CALLBACK_FAILED)&&f.calls==1&&!f.acks,"User callback fault wins over acknowledgement fault and saves conservative refusal");
    f.fail_callback=false;f.fail_ack=false;f.accept=true;
    (void)f.desktop.next(&f.batch,false)!!;check(f.calls==1&&f.acks==1&&f.window.info()!!.id.equals(f.window.id),"Retry never repeats faulting user code and keeps saved refusal despite changed model");
    f.target.release()!!;f.request={1,2};
    check(f.desktop.next(&f.batch,false)!!==host::Step.CLOSED&&f.calls==1&&f.acks==2,"Expired weak target accepts close without invoking callback");f.close();
}
fn void external_decisions()
{
    Fixture* f=mem::new(Fixture);defer mem::free(f);f.init();f.bind();f.request={1,1};f.fail_ack=true;
    f.trace.terminals[0].count=1;f.trace.terminals[0].events[0]={.kind=input::Kind.TEXT,.scalar=(input::Scalar)'z'};
    check(@fault_is(f.desktop.next(&f.batch,false),ACK_FAILED)&&f.calls==1,"Automatic decision remains saved after failed acknowledgement");
    f.fail_ack=false;f.desktop.decide_window_close(f.window,f.request,false)!!;
    check(f.desktop.next(&f.batch,false)!!==host::Step.INPUT&&f.batch.input.storage[0].scalar==(input::Scalar)'z'&&f.calls==1&&f.acks==1,"Manual acknowledgement retires old automatic request without discarding held text");
    f.request={1,2};f.fail_ack=true;check(@fault_is(f.desktop.next(&f.batch,false),ACK_FAILED)&&f.calls==2,"Second automatic request gets its own saved decision");
    f.fail_ack=false;f.request={2,9};(void)f.desktop.next(&f.batch,false)!!;
    check(f.calls==3&&f.acks==2,"Changed native window identity and sequence receive an independent callback on the next native poll");
    (void)f.desktop.next(&f.batch,false)!!;check(f.calls==3&&f.acks==2,"Replaced request callback remains once-only on later native polls");
    f.request={2,10};f.fail_ack=true;check(@fault_is(f.desktop.next(&f.batch,false),ACK_FAILED)&&f.calls==4,"Final request stays pending for external native closure");
    f.fail_ack=false;f.native_closed=true;
    check(f.desktop.next(&f.batch,false)!!==host::Step.CLOSED&&f.calls==4&&f.acks==2,"Authoritative native closed result retires held Window without replaying callback");f.close();
}
struct Owned {uint* drops;}
fn void Owned.dispose(&self){if(self.drops)(*self.drops)++;self.drops=null;}
fn bool? owned_callback(close_capture::View{Owned} capture,entity::Context{fake::Model} model,windows::Context window){return false;}
fn void ownership_and_root()
{
    Fixture* f=mem::new(Fixture);defer mem::free(f);f.init();Owned first={&f.drops};
    windows::CloseBinding stale=should_close::adopt{fake::Model,Owned}(f.window,f.target,&first,&owned_callback)!!;
    check(!first.drops,"Capture adoption explicitly consumes owned source");
    Owned second={&f.drops};f.binding=should_close::adopt{fake::Model,Owned}(f.window,f.target,&second,&owned_callback)!!;
    check(f.drops==1&&@fault_is(stale.cancel(),windows::STALE_CLOSE_BINDING),"Replacement disposes previous owned capture and revokes old cancellation token");
    f.bind();check(f.drops==2,"Typed replacement disposes second owned capture once");
    entity::Entity{fake::Model} copy=f.store.new({33})!!;ui::view::View{fake::Model} root=ui::view::adopt{fake::Model}(&f.app,&copy,&fake::render)!!;
    ui::views::AnyView erased=ui::view::erase{fake::Model}(&f.views,&root)!!;f.window=f.window.replace_root(&erased)!!;
    f.request={1,1};f.cancel=true;f.remove=true;
    check(f.desktop.next(&f.batch,false)!!==host::Step.CLOSED&&f.calls==1&&f.acks==1,"Callback survives root replacement; self cancellation and explicit Window removal finish after native acknowledgement");
    f.close();
    Fixture* g=mem::new(Fixture);defer mem::free(g);g.init();Owned final_capture={&g.drops};
    g.binding=should_close::adopt{fake::Model,Owned}(g.window,g.target,&final_capture,&owned_callback)!!;g.close();
    check(g.drops==1,"Window teardown disposes live owned callback capture exactly once");
}
fn void run(){ordinary_and_retry();faults_and_weak_target();external_decisions();ownership_and_root();io::printn("Window should-close focused checks passed: typed callbacks, refusal/acceptance, exact request retry, external decisions, fault denial, weak target, ownership, root replacement and teardown");}
