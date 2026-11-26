module application_path_checks;
import gpui,platform::services,std::io,libc;
alias svc=module platform::services;
fn void check(bool value,String message)
{ if (!value) { io::eprintfn("APPLICATION PATH FAILED: %s",message); libc::exit(1); } }
macro bool @fault_is(#expression,fault expected)
{ if (catch err=#expression) return err==expected; return false; }
fn void run()
{
    svc::Context context;
    check(@fault_is(context.app_path(),svc::CLOSED),"Uninitialized context rejects path query");
    context.init()!!; svc::Context moved=context;
    check(@fault_is(moved.app_path(),svc::MOVED),"Copied context rejects path query");
    uint thread=context.thread; context.thread++;
    check(@fault_is(context.app_path(),svc::WRONG_THREAD),"Wrong owning thread rejects path query"); context.thread=thread;
    context.busy=true; check(@fault_is(context.app_path(),svc::BUSY),"Busy context rejects path query"); context.busy=false;
    svc::Path path=context.app_path()!!;
    check(path.value()!!.len>0 && !context.busy,"Successful query returns copied nonempty path and restores context");
    context.close()!!; check(@fault_is(context.app_path(),svc::CLOSED),"Closed context rejects path query");
    gpui::App app;
    check(@fault_is(app.app_path(),gpui::APP_CLOSED),"Uninitialized App rejects before backend query");
    app.init()!!; gpui::App copied=app;
    check(@fault_is(copied.app_path(),gpui::APP_MOVED),"Copied App rejects before backend query");
    thread=app.thread; app.thread++;
    check(@fault_is(app.app_path(),gpui::WRONG_THREAD),"Wrong App thread rejects before backend query"); app.thread=thread;
    check(app.app_path()!!.value()!!==path.value()!!,"App facade returns the same copied executable path");
    app.close()!!; check(@fault_is(app.app_path(),gpui::APP_CLOSED),"Closed App rejects before backend query");
    io::printn("Application path checks passed: copied result and Context/App lifecycle/address/thread/busy admission");
}
