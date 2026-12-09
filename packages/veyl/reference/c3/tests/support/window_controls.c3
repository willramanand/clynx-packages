module platform::desktop;
import gpu;
fn WindowServices system_window_services(gpu::BackendPreference preference=gpu::BackendPreference.AUTO) => {};

module platform::windowing;
fn DpiAwareness current_awareness() => DpiAwareness.UNKNOWN;

module window_controls_probe_checks;
import gpui, gpui::desktop @public, gpui::entity, ui::windows @public, ui::views, ui::view;
import platform::desktop @public, platform::windowing, desktop_checks @public, window_controls_checks, ownership, std::io;
alias host=module gpui::desktop;
alias driver=module platform::desktop;
alias controls=module platform::windowing;
alias checks=module window_controls_checks;
alias entity=module gpui::entity;
alias views=module ui::views;
alias view=module ui::view;
alias windows=module ui::windows;
struct Harness { desktop_checks::Trace trace; controls::Options options; controls::State[8] states; uint commands,titles,resizes,decisions; bool malformed,reentrant;controls::BackgroundStatus[8] backgrounds;uint backgrounds_set; }
fn controls::BackgroundStatus? background_set(void* user,void* target,controls::BackgroundAppearance appearance)
{
    Harness* h=user;desktop_checks::Terminal* terminal=target;h.backgrounds_set++;
    h.reentrant=checks::@fault_is(h.trace.host.background_appearance(h.trace.current),host::HOST_BUSY);
    h.backgrounds[terminal.id-1]={.requested=appearance,.configured=true,.available=true,.accepted=true,.surface=controls::SurfaceTransparency.UNSUPPORTED};return h.backgrounds[terminal.id-1];
}
fn controls::BackgroundStatus? background_query(void* user,void* target)
{Harness* h=user;desktop_checks::Terminal* terminal=target;controls::BackgroundStatus value=h.backgrounds[terminal.id-1];if(h.malformed){value.available=false;value.accepted=true;}return value;}
fn void*? open_options(void* user,controls::Options options)
{
    Harness* h=user; h.options=options;
    void* target=desktop_checks::open(&h.trace,(String)options.title_storage[:options.title_length],options.bounds.width,options.bounds.height)!;
    desktop_checks::Terminal* terminal=target;
    h.states[terminal.id-1]={.bounds=options.bounds,.restore_bounds=options.bounds,.dpi=96,.scale=1,.visible=options.show,.active=options.focus,
        .title_storage=options.title_storage,.title_length=options.title_length,.display_storage=options.display_storage,.display_length=options.display_length};
    return target;
}
fn controls::State? query(void* user,void* target)
{
    Harness* h=user; desktop_checks::Terminal* terminal=target;
    h.reentrant=checks::@fault_is(h.trace.host.window_state(h.trace.current),host::HOST_BUSY);
    controls::State state=h.states[terminal.id-1]; if (h.malformed) state.scale=0;
    return state;
}
fn void? command(void* user,void* target,controls::Command command)
{
    Harness* h=user; desktop_checks::Terminal* terminal=target; controls::State* state=&h.states[terminal.id-1];
    switch (command)
    {
        case MINIMIZE: state.minimized=true;
        case MAXIMIZE: state.maximized=true;
        case RESTORE: state.maximized=false; state.minimized=false; state.fullscreen=false;
        case TOGGLE_FULLSCREEN: state.fullscreen=!state.fullscreen;
        case SHOW: state.visible=true;
        case HIDE: state.visible=false;
        case ACTIVATE: state.visible=true; state.active=true;
    }
    h.commands++; terminal.dirty=true;
}
fn void? title(void* user,void* target,String value)
{
    Harness* h=user; desktop_checks::Terminal* terminal=target; controls::State* state=&h.states[terminal.id-1];
    state.title_storage={}; state.title_length=(uint)value.len; foreach (i,byte : value) state.title_storage[i]=byte; h.titles++;
}
fn void? resize(void* user,void* target,uint width,uint height)
{
    Harness* h=user; desktop_checks::Terminal* terminal=target;
    terminal.width=width; terminal.height=height; terminal.dirty=true; h.resizes++;
    h.states[terminal.id-1].bounds.width=width; h.states[terminal.id-1].bounds.height=height;
}
fn void? close_decision(void* user,void* target,controls::CloseRequest request,bool accept)
{
    Harness* h=user; desktop_checks::Terminal* terminal=target; controls::State* state=&h.states[terminal.id-1];
    if (request.window!=terminal.id || request.sequence!=state.close_request.sequence) return controls::STALE_CLOSE_REQUEST~;
    state.close_request={}; h.decisions++; if (accept) terminal.alive=false;
}
fn void run() @noinline
{
    gpui::App app; app.init()!!; entity::Store{desktop_checks::Model} store; store.init(&app)!!;
    views::Registry erased; erased.init(&app)!!; entity::Entity{desktop_checks::Model} model=store.new({12})!!;
    view::View{desktop_checks::Model} root=view::adopt{desktop_checks::Model}(&app,&model,&desktop_checks::render)!!;
    views::AnyView prepared=view::erase{desktop_checks::Model}(&erased,&root)!!;
    host::Host desktop; Harness* h=mem::new(Harness); defer mem::free(h); h.trace.host=&desktop;
    host::init_driver(&desktop,&app,desktop_checks::ops(&h.trace))!!;
    controls::Options options=controls::options("Configured café",640,480)!!; options.close_requests=true; options.show=false;options.movable=false;options.background=controls::BackgroundAppearance.BLURRED;options.initial_state=controls::OpenState.FULLSCREEN;
    checks::check(checks::@fault_is(desktop.open_options(&prepared,options),controls::UNAVAILABLE) && prepared.registry && !desktop.windows.count,"Missing optional driver hooks preserve root and legacy driver contract");
    desktop.state.services={.open=&open_options,.query=&query,.command=&command,.title=&title,.resize=&resize,.close=&close_decision};
    h.trace.fail_open=true;
    checks::check(checks::@fault_is(desktop.open_options(&prepared,options),desktop_checks::OPEN_FAILED) && prepared.registry && !desktop.windows.count,"Failed configured native creation rolls back CPU record and preserves caller root"); h.trace.fail_open=false;
    views::AnyView second=prepared.clone()!!;
    windows::AnyWindowHandle a=desktop.open_options(&prepared,options)!!; h.trace.current=a;
    windows::AnyWindowHandle b=desktop.open_options(&second,options)!!;
    checks::check(!h.options.movable&&h.options.background==controls::BackgroundAppearance.BLURRED,"V258/V259 Host passes copied custom-drag/background policy to its private driver without rewriting it");
    checks::check(h.options.initial_state==controls::OpenState.FULLSCREEN&&!h.states[0].visible&&!h.states[0].fullscreen,"V260 Host forwards initial placement intent independently of actual hidden-window state");
    checks::check(checks::@fault_is(desktop.background_appearance(a),controls::UNAVAILABLE),"V259 absent background hooks preserve existing Host drivers");
    desktop.state.services.background_set=&background_set;desktop.state.services.background_query=&background_query;
    controls::BackgroundStatus background=desktop.set_background_appearance(a,controls::BackgroundAppearance.BLURRED)!!;
    checks::check(background.accepted&&background.surface==controls::SurfaceTransparency.UNSUPPORTED&&h.reentrant&&desktop.background_appearance(a)!!.requested==controls::BackgroundAppearance.BLURRED,"V259 Host forwards checked background service and reports surface support separately");
    uint background_calls=h.backgrounds_set;checks::check(checks::@fault_is(desktop.set_background_appearance(a,bitcast(99U,controls::BackgroundAppearance)),controls::INVALID_OPTIONS)&&h.backgrounds_set==background_calls,"V259 bad background rejects before driver mutation");
    h.malformed=true;checks::check(checks::@fault_is(desktop.background_appearance(a),controls::INVALID_STATE),"V259 malformed background status cannot escape driver");h.malformed=false;
    controls::State state=desktop.window_state(a)!!;
    checks::check(desktop.window_bounds(a)!!.state==controls::OpenState.WINDOWED&&desktop.window_bounds(a)!!.restore.width==640,"V260 requested hidden fullscreen is separate from actual native restore snapshot");
    checks::check(!prepared.registry && !second.registry && state.title()!!=="Configured café" && !state.visible && h.reentrant,"Configured creation copies options and checked query rejects callback reentry");
    desktop.window_command(a,controls::Command.TOGGLE_FULLSCREEN)!!;
    desktop.set_window_title(a,"Changed")!!; desktop.resize_window(a,700,500)!!;
    state=desktop.window_state(a)!!;
    checks::check(state.fullscreen && state.title()!!=="Changed" && state.bounds.width==700 && h.commands==1 && h.titles==1 && h.resizes==1,"Host commands target the owned private window and return copied state");
    uint commands=h.commands;
    checks::check(checks::@fault_is(desktop.window_command(a,bitcast((uint)99,controls::Command)),controls::INVALID_OPTIONS) && h.commands==commands,"Invalid command rejects before private transport");
    h.malformed=true;
    checks::check(checks::@fault_is(desktop.window_state(a),controls::INVALID_STATE),"Malformed native state cannot escape public query"); h.malformed=false;
    host::RoutedBatch* batch=mem::new(host::RoutedBatch); defer mem::free(batch);
    (void)desktop.next(batch,false)!!; (void)desktop.next(batch,false)!!;
    h.states[0].close_request={1,1}; h.trace.terminals[0].dirty=true;
    checks::check(desktop.next(batch,false)!!==host::Step.INPUT && batch.window.id.equals(a.id) && !batch.input.count && desktop.window_state(a)!!.close_request.present(),"Close-only dirty packet wakes Host.next without changing ordinary input Event ABI");
    state=desktop.window_state(a)!!;
    checks::check(checks::@fault_is(desktop.decide_window_close(b,state.close_request,true),controls::STALE_CLOSE_REQUEST) && !h.decisions,"Close authority is checked against the exact destination window");
    desktop.decide_window_close(a,state.close_request,false)!!;
    checks::check(!desktop.window_state(a)!!.close_request.present() && checks::@fault_is(desktop.decide_window_close(a,state.close_request,true),controls::STALE_CLOSE_REQUEST),"Veto clears current token and stale duplicate cannot later close");
    h.states[0].close_request={1,2}; desktop.decide_window_close(a,{1,2},true)!!;
    checks::check(desktop.next(batch,false)!!==host::Step.CLOSED && checks::@fault_is(desktop.window_state(a),windows::STALE_WINDOW),"Accepted request retires checked Host identity through normal close path");
    host::Host moved=desktop;
    checks::check(checks::@fault_is(moved.window_command(b,controls::Command.HIDE),host::HOST_MOVED),"Moved Host cannot address native controls");
    uint thread=app.thread; app.thread++;
    checks::check(checks::@fault_is(desktop.window_state(b),gpui::WRONG_THREAD),"Optimized Host controls preserve main-thread validation"); app.thread=thread;
    desktop.close()!!; erased.close()!!; store.close()!!; app.close()!!;
    checks::check(h.trace.opened==h.trace.closed,"Configured native targets close exactly once");
    io::printn("Windows controls V199 Host fake checks passed: options/root rollback, checked commands/query/reentry, close-only routing/veto/foreign/stale identity and explicit teardown");
}
