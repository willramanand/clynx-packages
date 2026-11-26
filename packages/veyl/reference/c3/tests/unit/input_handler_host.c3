module input_handler_host_checks;
import gpui @public,gpui::entity @public,gpui::desktop @public,gpui::desktop::keys;
import ui,ui::elements @public,ui::windows @public,ui::view,ui::views,ui::input_handler @public,ui::input_handler::capture;
import input,input::bindings,platform::desktop @public,desktop_checks,std::io,libc;
alias ih=module ui::input_handler;alias el=module ui::elements;alias w=module ui::windows;
alias host=module gpui::desktop;alias entity=module gpui::entity;alias fake=module desktop_checks;
struct Trace {fake::Trace native;ih::Handler handler,teardown;ih::Control current;input::TextInput settings;uint calls,changes,raw,acks;bool consumed,barrier_rejected;char[128] text;uint length;bool candidate_geometry;uint last_geometry;}
struct TeardownProbe {Trace* trace;}
fn void TeardownProbe.dispose(&self)
{
    if(self.trace)
    {
        if(catch error=self.trace.current.accept())self.trace.barrier_rejected=error==gpui::GLOBAL_BUSY;
        *self={};
    }
}
fn void? teardown_callback(capture::View{fake::Model,TeardownProbe} view,entity::Context{fake::Model} model,ih::Control control,ih::Request request){}
fn void check(bool value,String message){if(!value){io::eprintfn("INPUT HANDLER HOST FAILED: %s",message);libc::exit(1);}}
fn void? provider(capture::View{fake::Model,Trace*} view,entity::Context{fake::Model} model,ih::Control control,ih::Request request)
{
    Trace* trace=view.read()!;trace.calls++;
    if(trace.teardown.registry){trace.current=control;trace.teardown.release()!;}
    switch(request.kind)
    {
        case ih::Kind.ACCEPTS_INPUT:control.accept()!;
        case ih::Kind.SELECTED_RANGE:
            if(trace.candidate_geometry)
            {check(request.ignore_disabled,"Native candidate queries selection ignoring disabled input");control.selected({5,6},true)!;}
            else {control.selected({trace.length,trace.length})!;}
        case ih::Kind.MARKED_RANGE:if(trace.candidate_geometry)control.range({1,6})!;
        case ih::Kind.BOUNDS_FOR_RANGE:
            trace.last_geometry=request.range.value.start;
            if(trace.candidate_geometry){control.bounds({request.element_bounds.x+(float)trace.last_geometry*5,request.element_bounds.y+(trace.last_geometry>=4?14:0),0,12})!;}
            else {control.bounds({request.element_bounds.x+1,request.element_bounds.y+1,0,12})!;}
        case ih::Kind.REPLACE_TEXT:
            check(trace.length+request.text.len<=trace.text.len,"Fixture text capacity");
            foreach(byte:request.text)trace.text[trace.length++]=byte;
            fake::Model value=model.read()!;value.height++;model.set(value)!;trace.changes++;control.accept()!;
        default:
    }
}
fn void? render(entity::Context{fake::Model} model,el::ComposeContext context)
{(void)model.read()!;Trace* trace=active_trace;(void)context.add(el::box((el::Key)3,30).width(el::px(80)).handle_input(trace.handler)!)!;}
Trace* active_trace;
fn void? acknowledge(void* user,void* target,input::KeyTicket ticket,bool consumed)
{Trace* trace=user;trace.acks++;trace.consumed=consumed;fake::key(&trace.native,target,ticket,consumed)!;}
fn bool? configure(void* user,void* target,input::TextInput settings)
{Trace* trace=user;trace.settings=settings;trace.native.texts++;return true;}
fn host::Step poll(host::Host* desktop,Trace* trace,host::RoutedBatch* batch,input::Event event)
{trace.native.terminals[0].events[0]=event;trace.native.terminals[0].count=1;return desktop.next(batch,false)!!;}
fn w::KeyDispatchResult dispatch(host::Host* desktop,host::RoutedBatch* batch,entity::Entity{fake::Model} target,input::bindings::Keymap* map,Trace* trace,ulong now)
{
    return keys::@dispatch{fake::Model}(desktop,batch,0,target,map,now;w::KeyStep step,w::KeyControl control,entity::Context{fake::Model} model,w::Context window)
    {if(step.phase==w::KeyPhase.RAW){trace.raw++;(void)model.read()!!;}}!!;
}
fn void run()
{
    gpui::App* app=mem::new(gpui::App);defer mem::free(app);app.init()!!;
    entity::Store{fake::Model} store;store.init(app)!!;entity::Entity{fake::Model} model=store.new({12})!!;
    ih::Registry handlers;handlers.init(app)!!;Trace* trace=mem::new(Trace);defer mem::free(trace);active_trace=trace;
    trace.handler=capture::bind{fake::Model,Trace*}(&handlers,model.downgrade()!!,trace,&provider)!!;
    TeardownProbe probe={trace};trace.teardown=capture::adopt{fake::Model,TeardownProbe}(&handlers,model.downgrade()!!,&probe,&teardown_callback)!!;
    ui::views::Registry views;views.init(app)!!;
    ui::view::View{fake::Model} typed=ui::view::clone_entity{fake::Model}(app,model,&render)!!;
    ui::views::AnyView root=ui::view::erase{fake::Model}(&views,&typed)!!;
    host::Host desktop;trace.native.host=&desktop;
    platform::desktop::Driver driver=fake::ops(&trace.native);driver.user=trace;driver.key=&acknowledge;driver.text=&configure;
    // Trace begins with fake::Trace, so the unchanged fake operations see the
    // same storage while the two callbacks add independent protocol evidence.
    host::init_driver(&desktop,app,driver)!!;w::AnyWindowHandle window=desktop.open(&root,"Input provider",100,80)!!;
    host::RoutedBatch* batch=mem::new(host::RoutedBatch);defer mem::free(batch);(void)desktop.next(batch,false)!!;
    el::Key[3] path={(el::Key)1,(el::Key)2,(el::Key)3};w::access(window)!!.tree.focus(window.find(path[..])!!)!!;
    (void)desktop.draw()!!;
    check(trace.barrier_rejected,"Nested final capture disposal cannot use a saved live provider Control through the App teardown barrier");
    check(trace.settings.target.slot!=0 && trace.settings.width==1 && trace.settings.height==12,"Host submits committed provider caret geometry and gives zero-width insertion boundaries one native pixel");
    (void)desktop.sync_text_input(window)!!;
    check(trace.settings.target.slot!=0 && trace.settings.width==1 && trace.settings.height==12,"Explicit Host text-input synchronization preserves actionless provider configuration");
    check(window.text_input()!!.target.slot!=0,"Public Window text-input query uses the same actionless provider configuration");
    trace.candidate_geometry=true;(void)desktop.sync_text_input(window)!!;
    check(trace.settings.target.slot&&trace.settings.composing&&trace.last_geometry==4,
        "Host explicit synchronization submits provider composition visual-line anchor to native text configuration");
    input::TextInput composed=trace.settings;(void)desktop.draw()!!;
    check(trace.last_geometry==4&&trace.settings.x==composed.x&&trace.settings.y==composed.y&&trace.settings.composing,
        "Host draw submits the same committed composition visual-line anchor");
    (void)desktop.text_input(window,{})!!;
    check(trace.last_geometry==4&&trace.settings.x==composed.x&&trace.settings.y==composed.y&&trace.settings.composing,
        "Host explicit text-input configuration retains authoritative generic provider composition geometry");
    trace.candidate_geometry=false;(void)desktop.sync_text_input(window)!!;
    input::bindings::Keymap map;
    input::Event key={.kind=input::Kind.KEY_DOWN,.key=input::Key.A,.key_ticket={1,1}};
    key.key_text=input::key_text(input::KeyTextMode.PREVIEW,"a")!!;
    check(poll(&desktop,trace,batch,key)==host::Step.INPUT,"Host publishes original native key");
    w::KeyDispatchResult result=dispatch(&desktop,batch,model,&map,trace,0);
    check(!result.consumed && trace.acks==1 && !trace.consumed && !trace.changes,"Unbound physical key requests native character translation without prematurely replacing provider text");
    check(poll(&desktop,trace,batch,{.kind=input::Kind.TEXT,.scalar=(input::Scalar)'a'})==host::Step.INPUT,"Host publishes translated text");
    result=dispatch(&desktop,batch,model,&map,trace,1);
    check(result.consumed && trace.changes==1 && trace.length==1 && trace.text[0]=='a' && model.read(app)!!.height==13,"Actual raw text default updates the same entity after the lexical model scope ends");
    input::bindings::Stroke[2] sequence={{.key=input::Key.K},{.key=input::Key.C}};
    (void)map.bind_sequence(sequence[..],(ui::Action)7)!!;
    key={.kind=input::Kind.KEY_DOWN,.key=input::Key.K,.key_ticket={1,2}};key.key_text=input::key_text(input::KeyTextMode.PREVIEW,"k")!!;
    check(poll(&desktop,trace,batch,key)==host::Step.INPUT,"Host publishes chord prefix");
    result=dispatch(&desktop,batch,model,&map,trace,2);
    check(result.pending&&result.consumed&&trace.acks==2&&trace.consumed&&trace.changes==1,"Pending chord acknowledges its native ticket once and withholds character insertion");
    result=keys::@expire{fake::Model}(&desktop,window,model,&map,2000;w::KeyStep step,w::KeyControl control,entity::Context{fake::Model} context,w::Context window_context){}!!;
    check(!result.pending&&trace.acks==2&&trace.changes==2&&(String)trace.text[:trace.length]=="ak","Expired chord replays its owned character through the provider without another native acknowledgement");
    trace.handler.release()!!;desktop.close()!!;views.close()!!;handlers.close()!!;model.release()!!;store.close()!!;app.close()!!;
    active_trace=null;io::printn("Input handler Host checks passed: native caret, translation decision, same-entity text delivery and owned chord replay");
}
