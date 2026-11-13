module app_facade_native_checks;
import gpui, platform::application @public, std::io, libc;
alias app=module platform::application;
fn void check(bool valid,String message) { if (!valid) { io::eprintfn("APP FACADE NATIVE CHECK FAILED: %s",message); libc::exit(1); } }
macro bool @fault_is(#expression,fault expected) { if (catch error=#expression) return error==expected; return false; }
// Read-only real Win32 smoke: no registry writes, no toasts, no jump list,
// no restart. Desktop-visible behaviour stays a human check.
fn void run()
{
    check(app::facade_abi_ok(),"C3 packet layout matches native ABI");
    gpui::App core; core.init()!!; app::Runtime runtime; runtime.init(&core)!!;
    app::KeyboardLayout layout=runtime.keyboard_layout()!!;
    check(layout.id().len>0 && layout.name().len>0,"Keyboard layout id and name non-empty");
    io::printfn("keyboard layout: %s (%s)",layout.id(),layout.name());
    bool auto_hide=runtime.should_auto_hide_scrollbars()!!;
    io::printfn("auto-hide scrollbars: %s",auto_hide);
    app::PowerMode mode=runtime.power_mode()!!;
    io::printfn("power mode: %s",mode);
    check(!runtime.state.facade.packaged,"Test executable has no package identity");
    app::IdleSleepGuard guard=runtime.prevent_idle_sleep("gpui-c3 facade smoke")!!;
    guard.release()!!;
    check(@fault_is(guard.release(),app::STALE_GUARD),"Released guard is stale");
    check(@fault_is(runtime.register_url_scheme("gpui-c3-test"),app::UNSUPPORTED),"URL scheme registration is unsupported");
    check(runtime.thermal_state()!!==app::ThermalState.NOMINAL,"Thermal state nominal");
    runtime.close()!!; core.close()!!;
    io::printn("App facade native checks passed: ABI facts, keyboard layout, UISettings, power mode, idle request");
}
