module window_chrome_probe_checks;
import gpui @public,gpui::desktop @public,gpui::entity,ui::windows @public,ui::views,ui::view;
import platform::desktop @public,platform::windowing,desktop_checks @public,window_chrome_checks,ownership,std::io;
alias host=module gpui::desktop;alias ch=module platform::windowing;
alias checks=module window_chrome_checks;alias windows=module ui::windows;
struct Probe {desktop_checks::Trace trace;ch::Options options;ch::State[8] states;ch::ChromeLayout[8] layouts;ch::FrameAppearanceStatus[8] appearances;uint sets,frames;bool reentrant,malformed;}
fn void*? open_target(void* user,ch::Options options)
{
    Probe* p=user;p.options=options;void* target=desktop_checks::open(&p.trace,(String)options.title_storage[:options.title_length],options.bounds.width,options.bounds.height)!;
    desktop_checks::Terminal* terminal=target;p.states[terminal.id-1]={.bounds=options.bounds,.restore_bounds=options.bounds,.dpi=96,.scale=1,.visible=options.show,.active=options.focus};return target;
}
fn ch::State? query_target(void* user,void* target)
{Probe* p=user;desktop_checks::Terminal* terminal=target;return p.states[terminal.id-1];}
fn void? set_chrome(void* user,void* target,ch::ChromeLayout layout)
{
    Probe* p=user;desktop_checks::Terminal* terminal=target;ch::State state=p.states[terminal.id-1];
    if(layout.width!=state.bounds.width||layout.height!=state.bounds.height||layout.dpi!=state.dpi)return ch::STALE_CHROME~;
    p.reentrant=checks::@fault_is(p.trace.host.window_chrome(p.trace.current),host::HOST_BUSY);
    p.layouts[terminal.id-1]=layout;p.sets++;terminal.dirty=true;
}
fn ch::ChromeStatus? query_chrome(void* user,void* target)
{
    Probe* p=user;desktop_checks::Terminal* terminal=target;ch::State state=p.states[terminal.id-1];ch::ChromeLayout layout=p.layouts[terminal.id-1];
    ch::ChromeStatus result={.mode=ch::ChromeMode.CLIENT,.width=state.bounds.width,.height=state.bounds.height,.dpi=state.dpi};
    if(layout.dpi==state.dpi&&layout.width==state.bounds.width&&layout.height==state.bounds.height){result.regions_ready=true;result.regions=layout.count;}
    if(p.malformed)result.mode=bitcast(99U,ch::ChromeMode);return result;
}
fn ch::FrameAccepted? set_frame(void* user,void* target,ch::FrameAppearance appearance)
{
    Probe* p=user;desktop_checks::Terminal* terminal=target;p.frames++;
    ch::FrameAccepted accepted={.dark=true,.border=true};p.appearances[terminal.id-1]={appearance,accepted,true};return accepted;
}
fn ch::FrameAppearanceStatus? query_frame(void* user,void* target)
{Probe* p=user;desktop_checks::Terminal* terminal=target;ch::FrameAppearanceStatus value=p.appearances[terminal.id-1];if(p.malformed)value.requested.corners=bitcast(99U,ch::CornerStyle);return value;}
fn void run() @noinline
{
    gpui::App app;app.init()!!;gpui::entity::Store{desktop_checks::Model} store;store.init(&app)!!;
    ui::views::Registry erased;erased.init(&app)!!;gpui::entity::Entity{desktop_checks::Model} model=store.new({12})!!;
    ui::view::View{desktop_checks::Model} root=ui::view::adopt{desktop_checks::Model}(&app,&model,&desktop_checks::render)!!;
    ui::views::AnyView prepared=ui::view::erase{desktop_checks::Model}(&erased,&root)!!;
    Probe* p=mem::new(Probe);defer mem::free(p);host::Host desktop;p.trace.host=&desktop;
    host::init_driver(&desktop,&app,desktop_checks::ops(&p.trace))!!;
    desktop.state.services={.open=&open_target,.query=&query_target};
    windows::AnyWindowHandle handle=desktop.open_options(&prepared,ch::options("Chrome",640,480)!!.with_chrome(ch::ChromeMode.CLIENT)!!)!!;p.trace.current=handle;
    checks::check(checks::@fault_is(desktop.set_window_chrome(handle,checks::layout()),ch::UNAVAILABLE)&&checks::@fault_is(desktop.window_chrome(handle),ch::UNAVAILABLE)&&
        checks::@fault_is(desktop.set_frame_appearance(handle,{}),ch::UNAVAILABLE)&&checks::@fault_is(desktop.frame_appearance(handle),ch::UNAVAILABLE),"all optional hooks explicitly unavailable on legacy driver");
    desktop.state.services.chrome_set=&set_chrome;desktop.state.services.chrome_query=&query_chrome;desktop.state.services.frame_set=&set_frame;desktop.state.services.frame_query=&query_frame;
    windows::access(handle)!!.desktop.needs_present=false;
    ch::ChromeLayout layout=checks::layout();desktop.set_window_chrome(handle,layout)!!;layout.regions[0].bounds.x=999;
    checks::check(p.sets==1&&p.layouts[0].regions[0].bounds.x==0&&p.reentrant&&desktop.window_chrome(handle)!!.regions_ready,"checked Host transport copies regions and guards callback reentry");
    checks::check(!windows::access(handle)!!.desktop.needs_present,"region metadata transport does not inject an idle presentation request");
    layout=checks::layout();layout.dpi=144;checks::check(checks::@fault_is(desktop.set_window_chrome(handle,layout),ch::STALE_CHROME)&&p.sets==1,"stale density preserves prior native layout");
    layout=checks::layout();layout.count=33;checks::check(checks::@fault_is(desktop.set_window_chrome(handle,layout),ch::INVALID_OPTIONS)&&p.sets==1,"malformed layout rejected before transport");
    ch::FrameAccepted accepted=desktop.set_frame_appearance(handle,{.dark=true,.border=ch::frame_rgb(0x224466)})!!;
    checks::check(accepted.dark&&accepted.border&&!accepted.corners&&desktop.frame_appearance(handle)!!.requested.border.rgb==0x224466,"partial appearance acceptance and copied request exposed exactly");
    checks::check(checks::@fault_is(desktop.set_frame_appearance(handle,{.text=ch::frame_color_none()}),ch::INVALID_OPTIONS)&&p.frames==1,"invalid appearance cannot reach private transport");
    p.malformed=true;checks::check(checks::@fault_is(desktop.window_chrome(handle),ch::INVALID_STATE)&&checks::@fault_is(desktop.frame_appearance(handle),ch::INVALID_STATE),"malformed private snapshots cannot escape facade");p.malformed=false;
    host::Host moved=desktop;checks::check(checks::@fault_is(moved.window_chrome(handle),host::HOST_MOVED),"copied Host fails anchor check");
    uint thread=app.thread;app.thread++;checks::check(checks::@fault_is(desktop.frame_appearance(handle),gpui::WRONG_THREAD),"owning thread guard retained in optimized path");app.thread=thread;
    desktop.close()!!;checks::check(checks::@fault_is(desktop.window_chrome(handle),host::HOST_CLOSED),"closed Host cannot address retired native window");erased.close()!!;store.close()!!;app.close()!!;
    checks::check(p.trace.opened==p.trace.closed,"all app-owned test targets retire exactly once");
    io::printn("Window chrome Host fake checks passed: optional capabilities, copied/stale geometry, appearance partial results, malformed/reentry/moved/thread/closed guards and cleanup");
}
