module platform::windows::raw @private;
import input, std::math;
struct NativeWindow { char opaque; }
struct Event
{
    uint kind;
    float x, y, delta;
    uint key, modifiers, repeat, width, height, scalar;
}
struct Input
{
    uint width, height;
    float mouse_x, mouse_y;
    uint down, dirty, count, overflow, focused;
    Event[128] events;
}
struct WindowHandles { void* instance; void* window; }
extern fn NativeWindow* open(char* title, uint width, uint height) @cname("platform_window_open");
extern fn void close(NativeWindow* window) @cname("platform_window_close");
extern fn int poll(NativeWindow* window, int wait, Input* input) @cname("platform_window_poll");
extern fn int handles(NativeWindow* window, WindowHandles* handles) @cname("platform_window_handles");
extern fn void invalidate(NativeWindow* window) @cname("platform_window_invalidate");
extern fn ulong ticks() @cname("platform_ticks");
extern fn uint thread_id() @cname("platform_thread_id");
extern fn uint input_fact(uint index) @cname("platform_input_fact");
const uint[] INPUT_FACTS = {
    (uint)Event::size, (uint)Input::size, (uint)$reflect(Event.x).offset, (uint)$reflect(Event.y).offset,
    (uint)$reflect(Event.delta).offset, (uint)$reflect(Event.key).offset, (uint)$reflect(Event.modifiers).offset,
    (uint)$reflect(Event.repeat).offset, (uint)$reflect(Event.width).offset, (uint)$reflect(Event.height).offset,
    (uint)$reflect(Input.mouse_x).offset, (uint)$reflect(Input.down).offset, (uint)$reflect(Input.dirty).offset,
    (uint)$reflect(Input.count).offset, (uint)$reflect(Input.overflow).offset, (uint)$reflect(Input.focused).offset,
    (uint)$reflect(Input.events).offset, input::CAPACITY,
    (uint)input::Kind.MOVE, (uint)input::Kind.PRESS, (uint)input::Kind.RELEASE, (uint)input::Kind.WHEEL,
    (uint)input::Kind.CANCEL, (uint)input::Kind.KEY_DOWN, (uint)input::Kind.KEY_UP,
    (uint)input::Kind.FOCUS_IN, (uint)input::Kind.FOCUS_OUT, (uint)input::Kind.RESIZE,
    (uint)input::Key.NONE, (uint)input::Key.TAB, (uint)input::Key.ENTER, (uint)input::Key.SPACE, (uint)input::Key.ESCAPE,
    (uint)input::SHIFT, (uint)input::CONTROL, (uint)input::ALT,
    (uint)$reflect(Event.scalar).offset, (uint)input::Kind.TEXT,
    (uint)input::Key.LEFT, (uint)input::Key.RIGHT, (uint)input::Key.HOME, (uint)input::Key.END,
    (uint)input::Key.BACKSPACE, (uint)input::Key.DELETE, (uint)input::Key.A, (uint)input::Key.Z, (uint)input::Key.Y,
    (uint)input::Key.C, (uint)input::Key.V, (uint)input::Key.X
};
fn bool verify_input_abi()
{
    foreach (index, value : INPUT_FACTS) if (input_fact((uint)index) != value) return false;
    return true;
}
fn input::Event? decode(Event raw)
{
    if (raw.kind < 1 || raw.kind > (uint)input::Kind.TEXT || raw.key > (uint)input::Key.X || raw.repeat > 1 || (raw.modifiers & ~7U)) return input::INVALID_EVENT~;
    input::Event result = {(input::Kind)raw.kind, raw.x, raw.y, raw.delta,
        (input::Key)raw.key, (input::Modifiers)raw.modifiers, (bool)raw.repeat, {raw.width, raw.height}, (input::Scalar)raw.scalar};
    if (!result.valid()) return input::INVALID_EVENT~;
    return result;
}
fn input::Batch? normalize(Input* raw)
{
    if (raw.overflow) return input::OVERFLOW~;
    if (raw.count > input::CAPACITY || raw.width > 16384 || raw.height > 16384 || raw.down > 1 || raw.focused > 1 || raw.dirty > 1) return input::INVALID_EVENT~;
    if (!math::is_finite(raw.mouse_x) || !math::is_finite(raw.mouse_y)) return input::INVALID_EVENT~;
    input::Batch result = {.size = {raw.width, raw.height}, .mouse_x = raw.mouse_x, .mouse_y = raw.mouse_y,
        .down = (bool)raw.down, .dirty = (bool)raw.dirty, .focused = (bool)raw.focused, .count = raw.count};
    for (uint i = 0; i < raw.count; i++) result.storage[i] = decode(raw.events[i])!;
    return result;
}
fn bool? poll_input(NativeWindow* window, bool wait, input::Batch* output)
{
    *output = {};
    Input raw;
    int status = poll(window, (int)wait, &raw);
    if (status == -1) return input::OVERFLOW~;
    if (status < 0) return input::PLATFORM_ERROR~;
    if (!status) return false;
    *output = normalize(&raw)!;
    return true;
}
