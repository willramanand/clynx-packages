// Checked fresh client extent; no message polling, key decision or DPI transform.
module platform::window;
import input,platform::windows::raw @public;
fn input::Size? client_extent(Window window)
{
    control_window_ok(window)!;input::Size result;
    control_result(raw::client_extent(window.state,&result.width,&result.height))!;
    if(result.width>16384||result.height>16384)return WINDOW_FAILED~;return result;
}

module platform::windows::raw @private;
extern fn int client_extent(NativeWindow* window,uint* width,uint* height) @cname("platform_window_client_extent");
