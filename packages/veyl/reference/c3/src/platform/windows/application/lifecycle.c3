// Private Windows application lifecycle seam. The caller's existing checked
// Host/Renderer pump owns message dispatch and key decisions; no second pump.
module platform::windows::application @private;
import platform::application;
alias PostQuitFn=fn void(int code);
extern fn void native_post_quit(int code) @cname("PostQuitMessage");
PostQuitFn post_quit_api=&native_post_quit;
fn void? post()
{
    if (!post_quit_api) return application::UNAVAILABLE~;
    post_quit_api(0);
}
extern fn void* native_power_open() @cname("platform_power_open");
extern fn void native_power_close(void* source) @cname("platform_power_close");
extern fn int native_power_count(void* source) @cname("platform_power_count");
extern fn int native_power_next(void* source) @cname("platform_power_next");
fn void*? open_power() { void* source=native_power_open(); if (!source) return application::UNAVAILABLE~; return source; }
fn uint? count_power(void* source)
{
    int count=native_power_count(source);
    if (count==-1) return application::EVENT_QUEUE_FULL~;
    if (count<0) return application::UNAVAILABLE~;
    return (uint)count;
}
fn application::CallbackKind? next_power(void* source)
{
    switch (native_power_next(source))
    {
        case 1: return application::CallbackKind.SYSTEM_SLEEP;
        case 2: return application::CallbackKind.SYSTEM_WAKE;
        case 3: return application::CallbackKind.POWER_MODE_CHANGE;
        default: return application::UNAVAILABLE~;
    }
}

module platform::application::adapter;
import platform::windows::application @public;
fn void? post_quit() => application::post();

module platform::application;
import platform::windows::application @public;
fn PowerDriver system_power_driver() @private => {&application::open_power,&application::native_power_close,&application::count_power,&application::next_power};
