// Fake native extents/density; actual retained layout, raster, hit and editor.
// No native windows, process-awareness changes or desktop movement.
module desktop_dpi_checks;
import gpui @public,gpui::desktop @public,gpui::entity @public,ui,ui::windows @public,ui::view,ui::views,ui::elements @public,ui::text_input;
import desktop_checks @public,window_lifecycle_checks @public,window_observation_checks @public;
import platform::desktop @public,platform::windowing,text @public,text::backend,text::editing,input,std::math,std::io,libc;
alias host=module gpui::desktop;alias windows=module ui::windows;alias el=module ui::elements;
alias entity=module gpui::entity;alias fake=module desktop_checks;alias controls=module platform::windowing;
alias edit=module text::editing;alias lifecycle=module window_lifecycle_checks;alias routes=module window_observation_checks;
excuse { QUERY_FAILURE,RENDER_FAILURE }
struct Editor {edit::Buffer value;ui::text_input::Controller controller;}
struct Model {Editor* editor;text::Font font;bool fail;uint renders;}
struct Query {float scale,peer_scale;bool minimized,fail,invalid;uint calls;input::TextInput settings;}
Query* query_state;
fn void check(bool condition,String message){if(!condition){io::eprintfn("HOST DPI FAILED: %s",message);libc::exit(1);}}
macro bool @fault_is(#expression,fault expected){if(catch error=#expression)return error==expected;return false;}
fn controls::State? query(void* user,void* target)
{
    Query* value=query_state;value.calls++;
    if(value.fail)return QUERY_FAILURE~;
    fake::Terminal* terminal=target;
    float density=terminal.id==1 ? value.scale:value.peer_scale;
    controls::State result={.bounds={13,17,terminal.width,terminal.height},.restore_bounds={13,17,terminal.width,terminal.height},.dpi=(uint)(density*96),.scale=density,.awareness=controls::DpiAwareness.PER_MONITOR_V2,.visible=true,.active=true,.minimized=value.minimized};
    if(value.invalid)result.scale=0;
    return result;
}
fn bool? text_input(void* user,void* target,input::TextInput settings)
{query_state.settings=settings;return true;}
fn void*? open_options(void* user,controls::Options options)
{return fake::open(user,(String)options.title_storage[:options.title_length],options.bounds.width,options.bounds.height);}
fn void? render(entity::Context{Model} context,el::ComposeContext builder)
{
    Model model=context.read()!;
    if(model.fail)return RENDER_FAILURE~;
    (void)builder.add(el::box((el::Key)10,24).bg(ui::rgb(0x203040)).on_click((ui::Action)7))!;
    (void)builder.add(el::box((el::Key)20,36).text_field((ui::Action)8,model.editor.value.value()!,20,model.editor.value.selection()!,ui::rgb(0xffffff)).font(model.font))!;
    (void)builder.add(el::box((el::Key)30,36).shaped_label("A",20,ui::rgb(0xffffff)).font(model.font))!;
    (void)builder.add(el::box((el::Key)40,150).shaped_label("A",128,ui::rgb(0xffffff)).font(model.font))!;
}
struct Fixture
{
    gpui::App app;entity::Store{Model} models;entity::Entity{Model} model;
    entity::Store{routes::TargetState} targets;entity::Entity{routes::TargetState} target;
    ui::views::Registry erased;host::Host desktop;fake::Trace driver;Query query;
    Editor editor;windows::AnyWindowHandle window;host::RoutedBatch batch;
}
fn void Fixture.init(&self)
{
    self.app.init()!!;self.models.init(&self.app)!!;self.targets.init(&self.app)!!;self.target=self.targets.new((routes::TargetState){})!!;
    self.erased.init(&self.app)!!;self.editor.value=edit::buffer("A")!!;
    text::backend::Layout probe;bool native=probe.open_font("A",20,{});probe.close();
    self.model=self.models.new({.editor=&self.editor,.font=native ? (text::Font){}:text::font("GPUI-C3-MetricsProbe")!!})!!;
    ui::view::View{Model} typed=ui::view::clone_entity{Model}(&self.app,self.model,&render)!!;
    ui::views::AnyView erased=ui::view::erase{Model}(&self.erased,&typed)!!;
    self.driver.host=&self.desktop;self.query.scale=1;self.query.peer_scale=1;query_state=&self.query;
    platform::desktop::Driver ops=fake::ops(&self.driver);ops.text=&text_input;ops.close=&lifecycle::fake_close;
    host::init_driver(&self.desktop,&self.app,ops,{.open=&open_options,.query=&query})!!;
    self.window=self.desktop.open(&erased,"Host logical DPI",240,320)!!;
    check(self.driver.terminals[0].width==240 && self.driver.terminals[0].height==320,"Creation sizes retain explicit raw Win32 policy");
    check(self.desktop.next(&self.batch,false)!!==host::Step.INPUT,"First native batch builds a real retained scene before publishing input");
    windows::access(self.window)!!.tree.focus(self.field())!!;self.window.refresh()!!;(void)self.desktop.draw()!!;
}
fn el::ElementId Fixture.field(&self)=>self.window.find({(el::Key)1,(el::Key)2,(el::Key)20})!!;
fn void Fixture.close(&self)
{
    self.desktop.close()!!;self.erased.close()!!;self.model.release()!!;self.target.release()!!;self.targets.close()!!;self.models.close()!!;self.app.close()!!;
    check(self.driver.closed==self.driver.opened,"Every fake native owner closes exactly once");query_state=null;
}
fn text::Run Fixture.run_for(&self,el::Key key)
{
    el::State* state=windows::access(self.window)!!.tree.state;
    foreach(node:state.nodes[:state.node_count])if(node.style.key==key)return node.text_run;
    check(false,"Authored shaped label exists in actual committed layout");return {};
}
fn ulong Fixture.ink(&self,text::Run run)
{
    text::Atlas* atlas=&windows::access(self.window)!!.tree.state.scene.atlas;ulong sum;
    for(uint y=0;y<run.pixel_height;y++)for(uint x=0;x<run.pixel_width;x++)sum+=atlas.pixels[(run.y+y)*text::WIDTH+run.x+x];
    return sum;
}
fn void density_and_editor() @noinline
{
    Fixture* f=mem::new(Fixture);defer mem::free(f);f.init();fake::Terminal* terminal=&f.driver.terminals[0];
    ui::Rect first_caret=f.window.text_caret(f.field())!!;text::Run first=f.run_for((el::Key)30);ulong first_ink=f.ink(first);ulong previous;
    float[4] densities={1,1.5f,2,1};
    foreach(i,scale:densities)
    {
        f.query.scale=scale;terminal.width=(uint)(240*scale);terminal.height=(uint)(320*scale);terminal.dirty=true;
        terminal.events[0]={.kind=input::Kind.RESIZE,.size={123,99}};
        terminal.events[1]={.kind=input::Kind.MOVE,.x=5*scale,.y=40*scale};terminal.events[2]={.kind=input::Kind.WHEEL,.x=5*scale,.y=40*scale,.delta=2};terminal.count=3;
        check(f.desktop.next(&f.batch,false)!!==host::Step.INPUT && f.window.density()!!==scale && f.window.info()!!.bounds.width==240 && f.window.info()!!.bounds.height==320,"Truthful density/physical extents reflow to stable logical viewport before input publishes");
        check(f.batch.input.storage[1].x==5 && f.batch.input.storage[1].y==40 && f.batch.input.storage[2].delta==2 && f.batch.input.storage[0].size.width==123 && f.batch.input.size.width==(uint)(240*scale),"Pointer positions normalize once; coalesced resize metadata, wheel delta and physical batch extent retain their units");
        (void)f.window.dispatch(f.batch.input.storage[0])!!;
        (void)f.window.dispatch(f.batch.input.storage[1])!!;
        check(!windows::access(f.window)!!.tree.state.layout_dirty,"Already-applied native resize routes without making the following logical pointer stale");
        text::Run run=f.run_for((el::Key)30);text::Run large=f.run_for((el::Key)40);ulong ink=f.ink(run);
        check(run.width==first.width && run.height==first.height && run.raster_scale==scale && ink,"Actual retained text preserves logical metrics and uses nonempty new-density masks");
        if(i==1 || i==2)check(ink>previous,"Fresh retained text ink coverage grows at1.5x and2x");
        if(i==3)check(ink==first_ink,"Returning to1x restores original fresh physical ink");
        previous=ink;
        check(large.raster_scale==scale && large.pixel_width>=(uint)(large.width*scale),"Logical128 labels produce physical masks at requested density including256px em");
        ui::Rect caret=f.window.text_caret(f.field())!!;input::TextInput input=f.window.text_input()!!;
        check(caret.x==first_caret.x && caret.y==first_caret.y && caret.height==first_caret.height && input.x==caret.x*scale && input.y==caret.y*scale && input.height==caret.height*scale,"Logical caret stays stable while device caret crosses exactly one scale boundary");
        check(f.desktop.sync_text_input(f.window)!! && f.query.settings.x==input.x && f.query.settings.height==input.height,"Host caret sync sends already-device geometry without double scaling");
        (void)f.desktop.text_input(f.window,input)!!;check(f.query.settings.x==input.x,"Explicit device text transport remains a passthrough");
        (void)f.desktop.draw()!!;
        check(f.desktop.draw()!!==0 && !f.app.needs_work()!!,"Unchanged density and clean targets settle without continuous redraw demand");
    }
    // An unchanged idle native extent cannot revive a deliberate logical pause.
    ulong paused_epoch=windows::access(f.window)!!.tree.state.committed_epoch;
    f.window.set_bounds({})!!;
    check(f.desktop.draw()!!==0 && !f.app.needs_work()!!,"Explicit logical zero consumes its redraw demand without presentation");
    check(f.desktop.next(&f.batch,false)!!==host::Step.IDLE && !f.window.info()!!.bounds.width && windows::access(f.window)!!.tree.state.committed_epoch==paused_epoch,"Unchanged idle native batch preserves logical pause and prior committed geometry");
    check(f.desktop.draw()!!==0 && !f.app.needs_work()!!,"Paused idle poll does not revive presentation or continuous work");
    // Fresh native geometry resumes the pause, then hit dispatch consumes the
    // Host's logical event directly at the fresh density.
    f.query.scale=2;terminal.width=480;terminal.height=640;terminal.count=3;
    terminal.events[0]={.kind=input::Kind.RESIZE,.size={480,640}};
    terminal.events[1]={.kind=input::Kind.PRESS,.x=10,.y=10};terminal.events[2]={.kind=input::Kind.RELEASE,.x=10,.y=10};
    check(f.desktop.next(&f.batch,false)!!==host::Step.INPUT,"Mixed density click packet admitted");
    (void)f.window.dispatch(f.batch.input.storage[0])!!;(void)f.window.dispatch(f.batch.input.storage[1])!!;check(f.window.dispatch(f.batch.input.storage[2])!!==(ui::Action)7,"Resize then click hits real newly laid-out logical control after one device conversion");
    windows::access(f.window)!!.tree.focus(f.field())!!;(void)f.editor.value.select(0,1)!!;f.window.refresh()!!;(void)f.desktop.draw()!!;
    terminal.events[0]={.kind=input::Kind.TEXT,.scalar=(input::Scalar)'B'};terminal.count=1;
    check(f.desktop.next(&f.batch,false)!!==host::Step.INPUT,"Editor scalar packet admitted");
    check(f.editor.controller.dispatch(&windows::access(f.window)!!.tree,f.field(),&f.editor.value,f.batch.input.storage[0])!!.changed(),"Actual focused editor consumes unchanged text metadata after density transition");
    f.window.refresh()!!;(void)f.desktop.draw()!!;check(f.editor.value.value()!!=="B","Editor model and reflowed text agree");
    f.query.minimized=true;f.query.scale=1.5f;terminal.dirty=true;terminal.events[0]={.kind=input::Kind.MOVE,.x=15,.y=30};terminal.events[1]={.kind=input::Kind.FOCUS_OUT};terminal.events[2]={.kind=input::Kind.CANCEL};terminal.events[3]={.kind=input::Kind.KEY_DOWN,.key=input::Key.F5,.key_ticket={1,99}};terminal.count=4;
    el::ElementId focused=windows::access(f.window)!!.tree.focused()!!;
    check(f.desktop.next(&f.batch,false)!!==host::Step.INPUT && f.batch.input.size.width==0,"Minimized state pauses surface while preserving delivered focus/cancel/key metadata");
    check(f.batch.input.storage[0].x==10 && f.batch.input.storage[0].y==20 && f.window.density()!!==2,"Paused input normalizes with captured native scale while prior usable Tree density is retained");
    foreach(event:f.batch.input.events()!!)(void)f.window.dispatch(event)!!;
    f.desktop.key_decision(f.window,{1,99},false)!!;
    check(windows::access(f.window)!!.tree.focused()!!.equals(focused) && f.desktop.draw()!!==0 && f.desktop.draw()!!==0 && !f.app.needs_work()!!,"Minimized focus/key cleanup preserves logical focus and settles without rendering or busy-loop demand");
    f.query.minimized=false;f.query.scale=1.5f;terminal.width=360;terminal.height=480;terminal.dirty=true;terminal.events[0]={.kind=input::Kind.FOCUS_IN};terminal.count=1;
    check(f.desktop.next(&f.batch,false)!!==host::Step.INPUT && f.window.density()!!==1.5f && f.window.info()!!.bounds.width==240,"Restore applies latest real density before next input");
    (void)f.window.dispatch(f.batch.input.storage[0])!!;(void)f.desktop.draw()!!;f.close();
}
fn void replay_and_failure() @noinline
{
    Fixture* f=mem::new(Fixture);defer mem::free(f);f.init();fake::Terminal* terminal=&f.driver.terminals[0];
    windows::VisualOrigin origin=windows::visual_origin(&f.app,f.window)!!;lifecycle::Trace callbacks;
    gpui::Subscription bounds=gpui::window_lifecycle_observation::observe_bounds{routes::TargetState,lifecycle::Payload}(&f.app,f.target,origin,{&callbacks,0},&lifecycle::changed)!!;
    for(uint i=0;i<gpui::LIFECYCLE_LIMIT;i++)f.window.bounds_changed()!!;
    f.query.scale=2;terminal.width=480;terminal.height=640;terminal.dirty=true;terminal.count=1;terminal.events[0]={.kind=input::Kind.KEY_DOWN,.key=input::Key.F5,.key_ticket={1,1}};
    uint polls=terminal.polls;uint queries=f.query.calls;f.batch.window={};
    check(@fault_is(f.desktop.next(&f.batch,false),gpui::CAPACITY) && terminal.polls==polls+1 && f.query.calls==queries+1 && f.window.density()!!==1 && !f.batch.window.registry && f.desktop.state.pending_dpi_valid,"Notice pressure retains captured raw key batch and snapshot before geometry/ticket/output publication");
    f.query.scale=1.5f;terminal.width=360;terminal.height=480;
    check(@fault_is(f.desktop.next(&f.batch,false),gpui::CAPACITY) && terminal.polls==polls+1 && f.query.calls==queries+1,"Retry never repolls or requeries a successful held geometry snapshot");
    (void)f.app.flush()!!;
    check(f.desktop.next(&f.batch,false)!!==host::Step.INPUT && terminal.polls==polls+1 && f.window.density()!!==2 && f.batch.input.size.width==480 && f.batch.input.storage[0].key_ticket.sequence==1,"Exact held geometry and key publish together after queue pressure clears");
    f.desktop.key_decision(f.window,{1,1},true)!!;(void)f.app.flush()!!;
    f.query.fail=true;terminal.count=1;terminal.events[0]={.kind=input::Kind.MOVE,.x=15,.y=30};polls=terminal.polls;
    check(@fault_is(f.desktop.next(&f.batch,false),QUERY_FAILURE) && f.desktop.state.pending_poll && terminal.polls==polls+1,"Query faults retain consumed raw input");
    f.query.fail=false;f.query.invalid=true;
    check(@fault_is(f.desktop.next(&f.batch,false),controls::INVALID_STATE) && terminal.polls==polls+1,"Invalid native scale retries original input without another poll");
    f.query.invalid=false;f.query.scale=9;
    check(@fault_is(f.desktop.next(&f.batch,false),host::INVALID_DPI) && terminal.polls==polls+1,"Truthful native density beyond supported raster bound rejects without consuming retained input");
    f.query.scale=1.5f;
    check(f.desktop.next(&f.batch,false)!!==host::Step.INPUT && terminal.polls==polls+1 && f.batch.input.storage[0].x==10 && f.batch.input.storage[0].y==20,"Once valid, raw positions normalize using admitted truthful density");(void)f.app.flush()!!;
    // A late render fault retains committed output and the original batch.
    Model model=f.model.read(&f.app)!!;model.fail=true;f.model.@update(&f.app;entity::Context{Model} context){context.set(model)!!;}!!;
    f.query.scale=2;terminal.width=480;terminal.height=640;terminal.count=1;terminal.events[0]={.kind=input::Kind.MOVE,.x=20,.y=40};polls=terminal.polls;
    ulong epoch=windows::access(f.window)!!.tree.state.committed_epoch;sz count=f.window.quads()!!.len;
    check(@fault_is(f.desktop.next(&f.batch,false),RENDER_FAILURE) && f.desktop.state.pending_poll && windows::access(f.window)!!.tree.state.committed_epoch==epoch && f.window.quads()!!.len==count,"Late reflow failure leaves prior committed scene/owners intact and keeps raw input for retry");
    model.fail=false;f.model.@update(&f.app;entity::Context{Model} context){context.set(model)!!;}!!;
    check(f.desktop.next(&f.batch,false)!!==host::Step.INPUT && terminal.polls==polls+1 && f.batch.input.storage[0].x==10,"Corrected model rebuilds before the retained raw batch publishes without native repoll");
    bounds.cancel()!!;f.close();
}
fn void admission_and_independence() @noinline
{
    Fixture* f=mem::new(Fixture);defer mem::free(f);f.init();
    ui::views::AnyView copy=f.window.root_clone()!!;f.query.fail=true;
    check(@fault_is(f.desktop.open(&copy,"Failed query",240,320),QUERY_FAILURE) && copy.registry && f.desktop.windows.count==1 && f.driver.closed==1,"Failed open query preserves caller root and closes admitted native owner once");
    check(@fault_is(f.desktop.open_options(&copy,controls::options("Failed options",480,640)!!),QUERY_FAILURE) && copy.registry && f.desktop.windows.count==1 && f.driver.closed==2,"Options admission query failure preserves root and exact cleanup");
    f.query.fail=false;f.query.peer_scale=2;
    windows::AnyWindowHandle peer=f.desktop.open_options(&copy,controls::options("Independent density",480,640)!!)!!;
    check(!copy.registry && peer.density()!!==2 && peer.info()!!.bounds.width==240 && f.window.density()!!==1 && f.driver.terminals[3].width==480,"Options retain raw requested extent while independent retained Windows use their own logical density");
    (void)f.desktop.draw()!!;uint primary_draws=f.driver.terminals[0].draws;
    f.query.peer_scale=1.5f;f.driver.terminals[3].width=360;f.driver.terminals[3].height=480;
    check(f.desktop.draw()!!==1 && f.driver.terminals[0].draws==primary_draws && f.window.density()!!==1 && peer.density()!!==1.5f,"One target density change does not dirty/rebuild/present an unrelated Window");
    f.driver.terminals[0].events[0]={.kind=input::Kind.MOVE,.x=bitcast(0x7fc00000U,float)};f.driver.terminals[0].count=1;
    f.desktop.state.cursor=0;
    uint polls=f.driver.terminals[0].polls;
    check(@fault_is(f.desktop.next(&f.batch,false),input::INVALID_EVENT) && f.desktop.state.pending_poll,"Malformed consumed raw batch remains explicitly held for close/retirement");
    check(@fault_is(f.desktop.next(&f.batch,false),input::INVALID_EVENT) && f.driver.terminals[0].polls==polls+1,"Malformed input retries cannot repoll a native source");
    f.close();
}
fn void run(){density_and_editor();replay_and_failure();admission_and_independence();io::printn("Retained Host DPI checks passed: real density/layout/editor/caret, once-only input, minimization, idle and transactional raw replay");}
