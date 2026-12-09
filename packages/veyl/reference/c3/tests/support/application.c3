module platform::application::adapter;
import platform::application;
fn void? post_quit() => application::UNAVAILABLE~;

module platform::application;
fn PowerDriver system_power_driver() @private => {};
fn FacadeDriver system_facade_driver() @private => {};

module application_probe_checks;
import platform::application, gpui, application_checks, std::io;
alias app=module platform::application;
alias checks=module application_checks;
fn void run()
{
    gpui::App core; core.init()!!; app::Runtime runtime; runtime.init(&core)!!; runtime.start()!!;
    (void)runtime.request_quit()!!;
    checks::check(checks::@fault_is(core.flush(),app::UNAVAILABLE) && !runtime.status()!!.quit_requested && !runtime.status()!!.quit_posted,"Portable adapter reports unavailable native quit rather than pretending to alter Windows state");
    runtime.finish()!!; runtime.close()!!; core.close()!!;
    io::printn("Application V204 portable capability checks passed: explicit unavailable quit transport with checked cleanup");
}
