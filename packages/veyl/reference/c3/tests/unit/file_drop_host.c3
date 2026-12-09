// Host uses its ordinary captured/replayed Batch path; services are fake and
// data is app-authored. This never registers OLE or reads dropped paths.
module file_drop_host_checks;
import gpui @public,gpui::desktop @public,gpui::entity,ui::windows @public,ui::view,ui::views;
import platform::desktop @public,platform::windowing,platform::wake @public,platform::services,input,desktop_checks @public,file_drop_checks @public,std::io;
alias host=module gpui::desktop;alias fake=module desktop_checks;alias checks=module file_drop_checks;
alias windows=module ui::windows;alias driver=module platform::desktop;alias controls=module platform::windowing;
excuse { EXPECTED_QUERY_ERROR }
struct Fixture {gpui::App app;entity::Store{fake::Model} store;ui::views::Registry views;host::Host desktop;fake::Trace trace;windows::AnyWindowHandle window;input::FilePaths paths;host::RoutedBatch batch;float scale;uint changes,activations;bool enabled,fail;}
Fixture* current;
fn controls::State? query(void* user,void* native)
{
    if(current.fail)return EXPECTED_QUERY_ERROR~;fake::Terminal* terminal=native;float scale=current.scale;
    return{.bounds={0,0,terminal.width,terminal.height},.restore_bounds={0,0,terminal.width,terminal.height},.dpi=(uint)(scale*96),.scale=scale,.visible=true,.active=true};
}
fn controls::FileDropStatus? enable(void* user,void* native,bool enabled)
{checks::check(checks::@fault_is(current.desktop.close(),host::HOST_BUSY),"Drop service cannot reenter owning Host");current.enabled=enabled;current.changes++;return{enabled,7,0,controls::FileDropError.NONE};}
fn controls::FileDropStatus? status(void* user,void* native)=>{current.enabled,7,0,controls::FileDropError.NONE};
fn void? command(void* user,void* native,controls::Command command)
{checks::check(command==controls::Command.ACTIVATE&&checks::@fault_is(current.desktop.close(),host::HOST_BUSY),"Submit activation remains scoped after poll, with Host reentry guarded");current.activations++;}
fn bool? poll(void* user,void* native,input::Batch* output,bool wait,uint timeout,platform::wake::Signal signal)
{
    bool alive=fake::poll(user,native,output,wait,timeout,signal)!;
    if(alive)mem::copy(&output.files,&current.paths,input::FilePaths::size);return alive;
}
fn void run() @noinline
{
    Fixture* f=mem::new(Fixture);current=f;defer mem::free(f);f.scale=1;f.app.init()!!;f.store.init(&f.app)!!;f.views.init(&f.app)!!;
    entity::Entity{fake::Model} model=f.store.new({12})!!;ui::view::View{fake::Model} root=ui::view::adopt{fake::Model}(&f.app,&model,&fake::render)!!;ui::views::AnyView erased=ui::view::erase{fake::Model}(&f.views,&root)!!;
    f.trace.host=&f.desktop;driver::Driver ops=fake::ops(&f.trace);ops.poll=&poll;
    host::init_driver(&f.desktop,&f.app,ops,{.query=&query,.command=&command,.file_drop=&enable,.file_drop_query=&status})!!;
    f.window=f.desktop.open(&erased,"File drop fake",100,80)!!;f.trace.current=f.window;(void)f.desktop.draw()!!;
    checks::check(!f.desktop.file_drop_status(f.window)!!.enabled&&!f.changes,"Native reception starts explicitly disabled");
    checks::check(f.desktop.enable_file_drops(f.window,true)!!.enabled&&f.changes==1,"Host forwards explicit enable through optional copied service");
    f.paths.append("C:/a.txt")!!;f.paths.append("D:/folder/é")!!;f.scale=1.5f;f.trace.terminals[0].width=150;f.trace.terminals[0].height=120;
    f.trace.terminals[0].events[0]={.kind=input::Kind.FILE_ENTER,.x=45,.y=60,.file_window=7,.file_session=1,.file_count=2};
    f.trace.terminals[0].events[1]={.kind=input::Kind.KEY_DOWN,.key=input::Key.F5,.key_ticket={7,1}};f.trace.terminals[0].count=2;f.fail=true;
    checks::check(checks::@fault_is(f.desktop.next(&f.batch,false),EXPECTED_QUERY_ERROR)&&f.desktop.state.pending_poll&&f.trace.terminals[0].pending.present(),"Query fault holds complete original copied file sidecar and undecided key");
    uint polls=f.trace.terminals[0].polls;f.paths.count=0;f.paths.used=0;f.paths.append("changed")!!;f.fail=false;
    checks::check(f.desktop.next(&f.batch,false)!!==host::Step.INPUT&&f.trace.terminals[0].polls==polls&&f.batch.input.storage[0].x==30&&f.batch.input.storage[0].y==40,"Held file batch replays without repoll and coordinates normalize exactly once at144dpi");
    platform::services::Path* copied=mem::new_array(platform::services::Path,32);defer mem::free(copied);
    checks::check(f.batch.input.copy_file_paths(0,copied[:32])!!==2&&copied[0].value()!!=="C:/a.txt","Replay publishes original paths rather than a later native source");
    (void)f.desktop.dispatch_batch_event(f.window,&f.batch.input,0)!!;
    checks::check(windows::access(f.window)!!.tree.state.file_drop.session==1,"Retained Window dispatch accepts the owned batch path carrier");
    f.desktop.key_decision(f.window,{7,1},true)!!;f.paths.count=0;f.paths.used=0;
    f.trace.terminals[0].events[0]={.kind=input::Kind.FILE_SUBMIT,.x=45,.y=60,.file_window=7,.file_session=1};f.trace.terminals[0].count=1;
    checks::check(f.desktop.next(&f.batch,false)!!==host::Step.INPUT,"Later Submit uses the same ordered native polling path");(void)f.desktop.dispatch_batch_event(f.window,&f.batch.input,0)!!;
    checks::check(!windows::access(f.window)!!.tree.state.file_drop&&f.activations==1,"Split-poll Submit activates once and releases copied retained session");
    checks::check(!f.desktop.enable_file_drops(f.window,false)!!.enabled,"Explicit disable revokes future delivery authority");
    f.paths.count=1;f.paths.used=1;f.paths.spans[0]={0,1};f.paths.bytes[0]=0;
    f.trace.terminals[0].events[0]={.kind=input::Kind.MOVE};f.trace.terminals[0].count=1;
    checks::check(checks::@fault_is(f.desktop.next(&f.batch,false),input::INVALID_EVENT)&&f.desktop.state.pending_poll&&f.batch.input.storage[0].kind==input::Kind.FILE_SUBMIT,"Malformed driver sidecar is retained as a checked fault before caller batch publication");
    f.desktop.close()!!;f.views.close()!!;f.store.close()!!;f.app.close()!!;checks::check(f.trace.opened==f.trace.closed,"Host closes every fake target once with no active external session");current=null;
    io::printn("File-drop Host passed: optional enable/status, full sidecar+key held replay without repoll,144dpi once-only normalization, split-poll retained dispatch and cleanup");
}
