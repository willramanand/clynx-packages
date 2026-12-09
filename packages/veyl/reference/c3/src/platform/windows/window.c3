module platform::window;
import platform, platform::windows::raw @public, input, libc;
import platform::wake @public;
import text::unicode;
fn Window? open(String title, uint width, uint height)
{
    if (title.len >= 255 || !unicode::valid_utf8(title) || !raw::verify_input_abi()) return WINDOW_FAILED~;
    foreach (byte : title) if (!byte) return WINDOW_FAILED~;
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
fn bool? poll(Window window, input::Batch* batch, bool wait, uint timeout_ms = uint::max)
{
    if (!window.state || window.thread != platform::thread_id()) return WINDOW_FAILED~;
    return raw::poll_input(window.state, wait, batch, timeout_ms);
}
fn void invalidate(Window window) { raw::invalidate(window.state); }
fn bool? poll_signal(Window window, input::Batch* batch, bool wait, uint timeout_ms, wake::Signal signal)
{
    if (!window.state || window.thread != platform::thread_id()) return WINDOW_FAILED~;
    return raw::poll_input(window.state, wait, batch, timeout_ms, signal.state);
}
fn void? key_decision(Window window, input::KeyTicket ticket, bool consumed)
{
    if (!window.state || window.thread != platform::thread_id()) return WINDOW_FAILED~;
    if (!ticket.present()) return input::STALE_KEY~;
    int status = raw::key_decision(window.state, ticket.window, ticket.sequence, (int)consumed);
    if (!status) return input::STALE_KEY~;
    if (status < 0) return WINDOW_FAILED~;
}
fn bool? text_input(Window window, input::TextInput settings)
{
    if (!window.state || window.thread != platform::thread_id() || !settings.valid()) return WINDOW_FAILED~;
    raw::TextInput native = {{settings.target.tree, settings.target.generation, settings.target.slot},
        settings.x, settings.y, settings.width, settings.height, (uint)settings.composing};
    int status = raw::text_input(window.state, &native);
    if (status < 0) return WINDOW_FAILED~;
    return status != 0;
}
