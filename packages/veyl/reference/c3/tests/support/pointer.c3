module pointer_probe_checks;
import gpui @public, gpui::desktop @public, gpui::entity, ui::windows @public, ui::views, ui::view;
import platform::desktop @public, platform::windowing, desktop_checks @public, window_controls_probe_checks @public, pointer_checks, text, std::io;
alias host=module gpui::desktop;
alias controls=module platform::windowing;
alias checks=module pointer_checks;
alias base=module window_controls_probe_checks;
alias windows=module ui::windows;
struct Probe { base::Harness harness; controls::CursorStyle[8] styles; uint sets,queries; bool reentrant,malformed; }
fn void? set_cursor(void* user,void* target,controls::CursorStyle style)
{
    Probe* p=user; desktop_checks::Terminal* terminal=target;
    p.reentrant=checks::@fault_is(p.harness.trace.host.cursor_style(p.harness.trace.current),host::HOST_BUSY);
    p.styles[terminal.id-1]=style; p.sets++;
}
fn controls::CursorStyle? query_cursor(void* user,void* target)
{
    Probe* p=user; desktop_checks::Terminal* terminal=target; p.queries++;
    return p.malformed ? bitcast((uint)99,controls::CursorStyle) : p.styles[terminal.id-1];
}
fn void run() @noinline
{
    checks::editor_checks(text::font("GPUI-C3-MetricsProbe")!!);
    gpui::App app; app.init()!!; entity::Store{desktop_checks::Model} store; store.init(&app)!!;
    views::Registry erased; erased.init(&app)!!; entity::Entity{desktop_checks::Model} model=store.new({12})!!;
    view::View{desktop_checks::Model} root=view::adopt{desktop_checks::Model}(&app,&model,&desktop_checks::render)!!;
    views::AnyView prepared=view::erase{desktop_checks::Model}(&erased,&root)!!;
    Probe* p=mem::new(Probe); defer mem::free(p); host::Host desktop; p.harness.trace.host=&desktop;
    host::init_driver(&desktop,&app,desktop_checks::ops(&p.harness.trace))!!;
    desktop.state.services={.open=&base::open_options,.query=&base::query,.command=&base::command,.title=&base::title,.resize=&base::resize,.close=&base::close_decision};
    controls::Options options=controls::options("Pointer",400,300)!!;
    windows::AnyWindowHandle handle=desktop.open_options(&prepared,options)!!; p.harness.trace.current=handle;
    checks::check(checks::@fault_is(desktop.set_cursor(handle,controls::CursorStyle.IBEAM),controls::UNAVAILABLE) &&
        checks::@fault_is(desktop.cursor_style(handle),controls::UNAVAILABLE),"Legacy fake driver has explicit unavailable cursor capability");
    desktop.state.services.cursor=&set_cursor; desktop.state.services.cursor_query=&query_cursor;
    desktop.set_cursor(handle,controls::CursorStyle.DRAG_LINK)!!;
    checks::check(desktop.cursor_style(handle)!!==controls::CursorStyle.DRAG_LINK && p.sets==1 && p.reentrant,"Host copies requested source style and rejects cursor callback reentry");
    checks::check(checks::@fault_is(desktop.set_cursor(handle,bitcast((uint)99,controls::CursorStyle)),controls::INVALID_OPTIONS) && p.sets==1,"Unknown cursor rejects before private transport");
    p.malformed=true; checks::check(checks::@fault_is(desktop.cursor_style(handle),controls::INVALID_STATE),"Malformed private cursor result cannot escape typed facade"); p.malformed=false;
    host::Host moved=desktop;
    checks::check(checks::@fault_is(moved.cursor_style(handle),host::HOST_MOVED),"Copied Host cannot access native cursor target");
    uint thread=app.thread; app.thread++;
    checks::check(checks::@fault_is(desktop.set_cursor(handle,controls::CursorStyle.ARROW),gpui::WRONG_THREAD),"Optimized Host cursor checks retain main-thread ownership"); app.thread=thread;
    handle.remove()!!;
    checks::check(checks::@fault_is(desktop.cursor_style(handle),windows::STALE_WINDOW),"Removed window cannot query recycled native cursor state");
    desktop.close()!!; erased.close()!!; store.close()!!; app.close()!!;
    checks::check(p.harness.trace.opened==p.harness.trace.closed,"Pointer service fixture retires native targets exactly once");
    io::printn("Pointer V203 Host checks passed: optional hooks, requested style copies, malformed/reentry/moved/thread/stale guards and explicit cleanup");
}
