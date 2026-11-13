module app_facade_native_checks;
import gpui, platform::application @public, std::io, libc;
alias app=module platform::application;
fn void check(bool valid,String message) { if (!valid) { io::eprintfn("APP FACADE NATIVE CHECK FAILED: %s",message); libc::exit(1); } }
extern fn int power_saving_decode(uint other_guid,uint data_length,uint data) @cname("platform_power_saving_decode");
macro bool @fault_is(#expression,fault expected) { if (catch error=#expression) return error==expected; return false; }
// Read-only real Win32 smoke: no registry writes, no toasts, no jump list,
// no restart. Desktop-visible behaviour stays a human check.
fn void run()
{
    check(app::facade_abi_ok(),"C3 packet layout matches native ABI");
    check(power_saving_decode(0,4,1)==1 && power_saving_decode(0,4,0)==0,"Battery-saver packet decodes on and off");
    check(power_saving_decode(0,4,2)==-1,"Battery-saver data outside {0,1} rejected");
    check(power_saving_decode(0,3,1)==-1 && power_saving_decode(0,8,1)==-1,"Battery-saver DataLength other than 4 rejected");
    check(power_saving_decode(1,4,1)==-1,"Other power-setting GUID ignored");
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
