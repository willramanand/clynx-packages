module desktop_key_checks;
import gpui,gpui::desktop @public,gpui::desktop::keys,gpui::entity,gpui::app_keystroke_observation;
import ui,ui::windows @public,ui::views,ui::view,ui::elements @public,input,input::bindings;
import platform::desktop @public,desktop_checks @public,app_keystroke_checks @public,std::io,libc;
alias host=module gpui::desktop;alias windows=module ui::windows;alias el=module ui::elements;
alias fake=module desktop_checks;alias entity=module gpui::entity;
struct Trace {fake::Trace native;uint attempts,steps,actions;bool consumed,fail_body,retire;}
struct Fixture {gpui::App app;entity::Store{fake::Model} store;entity::Entity{fake::Model} model;ui::views::Registry views;host::Host host;Trace trace;windows::AnyWindowHandle window;host::RoutedBatch batch;ulong serial;}
excuse {BODY_FAILED}
fn void check(bool value,String message){if(!value){io::eprintfn("DESKTOP KEY FAILED: %s",message);libc::exit(1);}}
macro bool @fault_is(#expression,fault expected){if(catch error=#expression)return error==expected;return false;}
fn void? key(void* user,void* target,input::KeyTicket ticket,bool consumed)
{
    Trace* trace=user;trace.attempts++;trace.consumed=consumed;
    check(@fault_is(trace.native.host.close(),host::HOST_BUSY),"Driver cannot close scoped key Host");
    check(!((fake::Terminal*)target).closed,"Native acknowledgement precedes requested window close");
    fake::key(&trace.native,target,ticket,consumed)!;
}
fn void? render(entity::Context{fake::Model} value,el::ComposeContext context)
{(void)value.read()!;(void)context.add(el::box((el::Key)3,30).on_click((ui::Action)1).on_action((ui::Action)1))!;}
fn void Fixture.init(&self)
{
    self.app.init()!!;self.store.init(&self.app)!!;self.views.init(&self.app)!!;
    self.model=self.store.new({12})!!;
    entity::Entity{fake::Model} root_model=self.model.clone()!!;
    ui::view::View{fake::Model} root=ui::view::adopt{fake::Model}(&self.app,&root_model,&render)!!;
    ui::views::AnyView erased=ui::view::erase{fake::Model}(&self.views,&root)!!;
    self.trace.native.host=&self.host;platform::desktop::Driver driver=fake::ops(&self.trace.native);driver.key=&key;
    host::init_driver(&self.host,&self.app,driver)!!;self.window=self.host.open(&erased,"Keys",100,80)!!;
    check(self.host.next(&self.batch,false)!!==host::Step.INPUT,"Initial fake Host poll");
    el::Key[3] path={(el::Key)1,(el::Key)2,(el::Key)3};windows::access(self.window)!!.tree.focus(self.window.find(path[..])!!)!!;
}
fn void Fixture.close(&self)
{self.host.close()!!;self.views.close()!!;self.model.release()!!;self.store.close()!!;self.app.close()!!;}
fn void Fixture.input(&self,input::Key key,input::Modifiers modifiers=(input::Modifiers)0)
{
    fake::Terminal* terminal=&self.trace.native.terminals[0];
    terminal.events[0]={.kind=input::Kind.KEY_DOWN,.key=key,.modifiers=modifiers,.key_ticket={1,++self.serial}};terminal.count=1;
    check(self.host.next(&self.batch,false)!!==host::Step.INPUT && self.batch.input.count==1,"Real Host ticket publication through fake driver");
}
fn windows::KeyDispatchResult? dispatch(Fixture* f,input::bindings::Keymap* map)
{
    return keys::@dispatch{fake::Model}(&f.host,&f.batch,0,f.model,map,f.serial;windows::KeyStep step,windows::KeyControl control,entity::Context{fake::Model} model,windows::Context window)
    {
        f.trace.steps++;
        check(@fault_is(f.host.close(),host::HOST_BUSY) && @fault_is(f.window.remove(),windows::WINDOW_BUSY),"Scoped body pins Host and native Window");
        if(step.phase==windows::KeyPhase.ACTION){fake::Model value=model.read()!;value.height++;model.set(value)!;f.trace.actions++;}
        if(f.trace.retire)window.remove_window()!;
        if(f.trace.fail_body)return BODY_FAILED~;
    };
}
fn void delivery_retry_and_faults()
{
    Fixture* f=mem::new(Fixture);defer mem::free(f);f.init();input::bindings::Keymap map;
    (void)map.bind({input::Key.F5,input::CONTROL},(ui::Action)1)!!;
    app_keystroke_checks::Trace* reports=mem::new(app_keystroke_checks::Trace);defer mem::free(reports);
    gpui::Subscription observer=app_keystroke_observation::observe{app_keystroke_checks::Payload}(&f.app,{reports,1},&app_keystroke_checks::reported)!!;
    f.input(input::Key.F5,input::CONTROL);f.batch.input.storage[0].key_ticket.window=2;
    check(@fault_is(dispatch(f,&map),input::STALE_KEY) && !f.trace.steps && !f.trace.attempts,"Foreign ticket rejects before application or driver effects");f.batch.input.storage[0].key_ticket.window=1;
    windows::KeyDispatchResult result=dispatch(f,&map)!!;
    check(result.commands==1 && result.consumed && f.trace.actions==1 && f.trace.native.keys==1 && f.trace.consumed && !windows::access(f.window)!!.desktop.pending.present(),"Actual accepted action acknowledges original native ticket consumed");
    check(f.app.flush()!!==1 && reports.snapshot.info.action==(ui::Action)1,"Host wrapper retains actual App-global key completion");
    uint steps=f.trace.steps;check(@fault_is(dispatch(f,&map),input::STALE_KEY) && f.trace.steps==steps,"Duplicate ticket rejected before callbacks");
    f.input(input::Key.F8);f.trace.native.terminals[0].fail_key=true;
    check(@fault_is(dispatch(f,&map),fake::KEY_FAILED) && !f.trace.consumed,"Unbound raw completion saves false decision when native send fails");
    steps=f.trace.steps;uint attempts=f.trace.attempts;
    check(@fault_is(dispatch(f,&map),input::KEY_PENDING) && f.trace.steps==steps && f.trace.attempts==attempts,"Failed acknowledgement fences callback replay");
    check(@fault_is(f.host.key_decision(f.window,f.batch.input.storage[0].key_ticket,true),input::INVALID_EVENT),"Caller cannot override saved actual decision");
    check(@fault_is(f.host.retry_key_decision(f.window),fake::KEY_FAILED) && !f.trace.consumed && f.trace.steps==steps,"Retry preserves saved false result without invoking application");
    f.trace.native.terminals[0].fail_key=false;f.host.retry_key_decision(f.window)!!;
    check(!f.trace.consumed && f.trace.native.keys==2 && @fault_is(f.host.retry_key_decision(f.window),input::STALE_KEY),"Successful retry clears ticket and saved completion once");(void)f.app.flush()!!;
    f.input(input::Key.F8);f.trace.fail_body=true;
    check(@fault_is(dispatch(f,&map),BODY_FAILED) && f.trace.consumed && f.trace.native.keys==3,"Post-admission callback fault conservatively consumes original native key");
    check(!f.host.state.busy && !windows::access(f.window)!!.desktop_busy && !windows::access(f.window)!!.tree.state.key_consumer,"Callback fault unwinds Host Window and consumer scopes");f.trace.fail_body=false;
    f.input(input::Key.F8);input::bindings::Keymap invalid=map;invalid.count=input::bindings::LIMIT+1;
    attempts=f.trace.attempts;steps=f.trace.steps;
    check(@fault_is(dispatch(f,&invalid),input::bindings::INVALID_MAP) && f.trace.attempts==attempts && f.trace.steps==steps,"Pre-admission invalid map preserves pending key without native acknowledgement");
    (void)dispatch(f,&map)!!;check(f.trace.native.keys==4,"Corrected map can consume previously unstarted ticket");(void)f.app.flush()!!;
    f.input(input::Key.F8);f.trace.fail_body=true;f.trace.native.terminals[0].fail_key=true;
    check(@fault_is(dispatch(f,&map),BODY_FAILED) && windows::access(f.window)!!.desktop.decision_ready && f.trace.consumed,"Callback fault remains primary when conservative native acknowledgement also fails");
    steps=f.trace.steps;check(@fault_is(dispatch(f,&map),input::KEY_PENDING) && f.trace.steps==steps,"Double failure still fences callback replay");
    f.trace.fail_body=false;f.trace.native.terminals[0].fail_key=false;f.host.retry_key_decision(f.window)!!;
    check(f.trace.native.keys==5 && f.trace.consumed,"Double-failure retry preserves conservative consumed decision");
    fake::Terminal* terminal=&f.trace.native.terminals[0];terminal.events[0]={.kind=input::Kind.KEY_UP,.key=input::Key.F8};terminal.count=1;
    check(f.host.next(&f.batch,false)!!==host::Step.INPUT,"Host publishes ordinary ticket-free key release");attempts=f.trace.attempts;
    (void)dispatch(f,&map)!!;check(f.trace.attempts==attempts,"Ticket-free key release never invents a native acknowledgement");
    observer.cancel()!!;f.close();
}
fn void named_pending_and_retirement()
{
    Fixture* f=mem::new(Fixture);defer mem::free(f);f.init();input::bindings::NamedKeymap* map=mem::new(input::bindings::NamedKeymap);defer mem::free(map);
    input::bindings::Stroke[2] sequence={{input::Key.K,input::CONTROL},{input::Key.F5,input::CONTROL}};
    (void)map.bind_sequence(sequence[..],(ui::Action)1)!!;
    f.input(input::Key.K,input::CONTROL);
    windows::KeyDispatchResult result=keys::@dispatch_when{fake::Model}(&f.host,&f.batch,0,f.model,map,0;windows::KeyStep step,windows::KeyControl control,entity::Context{fake::Model} model,windows::Context window){}!!;
    check(result.pending && result.consumed && f.trace.consumed && f.trace.native.keys==1,"Named chord prefix acknowledges native input while retaining resolver state");
    uint raw;result=keys::@expire_when{fake::Model}(&f.host,f.window,f.model,map,1000;windows::KeyStep step,windows::KeyControl control,entity::Context{fake::Model} model,windows::Context window){if(step.phase==windows::KeyPhase.RAW)raw++;}!!;
    check(!result.pending && raw==1 && f.trace.native.keys==1,"Named expiry replays buffered raw input without inventing native acknowledgement");
    input::bindings::Keymap numeric;
    result=keys::@expire{fake::Model}(&f.host,f.window,f.model,&numeric,1000;windows::KeyStep step,windows::KeyControl control,entity::Context{fake::Model} model,windows::Context window){}!!;
    check(!result.pending && f.trace.native.keys==1,"Numeric expiry also shares consumer without inventing a ticket");
    f.serial=1000;f.input(input::Key.F8);
    check(@fault_is(keys::@expire{fake::Model}(&f.host,f.window,f.model,&numeric,1001;windows::KeyStep step,windows::KeyControl control,entity::Context{fake::Model} model,windows::Context window){},input::KEY_PENDING),"Expiry cannot jump ahead of a published undecided native key");f.trace.retire=true;
    result=dispatch(f,&numeric)!!;
    check(result.retired && f.trace.consumed==result.consumed && f.trace.native.keys==2 && f.trace.native.closed==1 && @fault_is(f.window.info(),windows::STALE_WINDOW),"Requested retirement sends actual native decision before closing Window exactly once");
    f.close();
}
fn void run(){delivery_retry_and_faults();named_pending_and_retirement();io::printn("Scoped desktop key consumption checks passed");}
