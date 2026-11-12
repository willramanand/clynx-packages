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

module platform::application::adapter;
import platform::windows::application @public;
fn void? post_quit() => application::post();
