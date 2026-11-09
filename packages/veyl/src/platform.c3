module platform::raw @private;

struct NativeWindow { char opaque; } // opaque pointer marker, never allocate
struct Input
{
    uint width, height;
    float mouse_x, mouse_y;
    uint pressed, released, down, dirty;
    float wheel_delta, wheel_x, wheel_y;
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
fn bool verify_input_abi() => input_fact(0) == Input::size &&
    input_fact(1) == $reflect(Input.wheel_delta).offset &&
    input_fact(2) == $reflect(Input.wheel_x).offset && input_fact(3) == $reflect(Input.wheel_y).offset;
