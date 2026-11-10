module platform::window;
import platform, platform::windows::raw @public, input, libc;
fn Window? open(String title, uint width, uint height)
{
    if (title.len >= 255 || !raw::verify_input_abi()) return WINDOW_FAILED~;
    char[256] buffer;
    foreach (index, c : title) buffer[index] = c;
    raw::NativeWindow* state = raw::open(&buffer[0], width, height);
    if (!state) return WINDOW_FAILED~;
    return {state, platform::thread_id()};
}
fn void close(Window* window)
{
    if (!window.state) return;
    if (window.thread != platform::thread_id()) libc::abort();
    raw::close(window.state); *window = {};
}
fn bool? poll(Window window, input::Batch* batch, bool wait)
{
    if (!window.state || window.thread != platform::thread_id()) return WINDOW_FAILED~;
    return raw::poll_input(window.state, wait, batch);
}
fn void invalidate(Window window) { raw::invalidate(window.state); }
