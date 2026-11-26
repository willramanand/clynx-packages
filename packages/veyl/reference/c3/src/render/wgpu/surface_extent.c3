// Actual client extent can change after open/resize or inside a modal loop
// without an ordinary poll. Keep caller Win32 pixels; never apply DPI twice.
module gpu;
import input,platform::window @public;
alias extent_window=module platform::window;
alias ClientExtentQuery @private=fn input::Size?(extent_window::Window window);
fn input::Size? query_client_extent(extent_window::Window window) @private=>extent_window::client_extent(window);
ClientExtentQuery client_extent_query @private=&query_client_extent;
fn input::Size? refresh_surface_extent(State* state) @private
{
    input::Size current=client_extent_query(state.window)!;
    if(current.width>16384||current.height>16384)return INVALID_SCENE~;
    state.input=current;return current;
}
