module application_native_checks;
import platform::application @public, platform::windows::application @public, gpui, application_checks, std::io;
alias app=module platform::application;
alias native=module platform::windows::application;
alias checks=module application_checks;
uint posted; int exit_code;
fn void fake_post(int code) { posted++; exit_code=code; }
fn void run()
{
    native::PostQuitFn previous=native::post_quit_api; defer native::post_quit_api=previous;
    native::post_quit_api=&fake_post;
    gpui::App core; core.init()!!; app::Runtime runtime; runtime.init(&core)!!; runtime.start()!!;
    (void)runtime.request_quit()!!;
    checks::check(!posted,"Public native Runtime does not synchronously mutate the thread quit queue");
    (void)core.flush()!!;
    checks::check(posted==1 && exit_code==0 && runtime.status()!!.quit_posted,"Private native adapter posts source exit code0 only after foreground delivery");
    runtime.finish()!!; runtime.close()!!; core.close()!!;
    gpui::App unavailable_core; unavailable_core.init()!!; app::Runtime unavailable; unavailable.init(&unavailable_core)!!; unavailable.start()!!;
    native::post_quit_api=null; (void)unavailable.request_quit()!!;
    checks::check(checks::@fault_is(unavailable_core.flush(),app::UNAVAILABLE) && !unavailable.status()!!.quit_requested && !unavailable.status()!!.quit_posted,"Missing native quit capability reports typed failure and retires request state");
    native::post_quit_api=&fake_post; (void)unavailable.request_quit()!!; (void)unavailable_core.flush()!!;
    checks::check(posted==2,"Recovered private adapter can be retried without duplicate native posting");
    unavailable.finish()!!; unavailable.close()!!; unavailable_core.close()!!;
    io::printn("Application V204 Windows adapter checks passed: real imported SDK signature, injected PostQuitMessage code/order/failure/recovery; no actual quit messages/windows/system mutations");
}
