module platform::windows::raw @private;
import input, std::math;
struct NativeWindow { char opaque; }
struct CompositionText { uint length, anchor, caret; char[2048] storage; }
struct KeyText { uint mode, length; char[256] storage; }
struct Scroll {uint unit;float x,y;uint touch_phase,source,enabled;}
struct Event
{
    uint kind;
    float x, y, delta;
    uint key, modifiers, repeat, width, height, scalar;
    CompositionText composition;
    KeyText key_text;
    input::KeyTicket key_ticket;
    uint button,pressed_button;
    ulong click_count;
    ulong file_window,file_session;uint file_first,file_count;
    Scroll scroll;
}
struct Input
{
    uint width, height;
    float mouse_x, mouse_y;
    uint down, dirty, count, overflow, focused;
    Event[128] events;
    uint file_count,file_used;input::FilePathSpan[32] file_spans;char[65536] file_bytes;
}
struct WindowHandles { void* instance; void* window; }
struct TextTarget { ulong tree, generation; uint slot; }
struct TextInput { TextTarget target; float x, y, width, height; uint composing; }
extern fn NativeWindow* open(char* title, uint width, uint height) @cname("platform_window_open");
extern fn void close(NativeWindow* window) @cname("platform_window_close");
extern fn int poll(NativeWindow* window, int wait, uint timeout_ms, Input* input) @cname("platform_window_poll_timeout");
extern fn int poll_wake(NativeWindow* window, int wait, uint timeout_ms, void* signal, Input* input) @cname("platform_window_poll_wake");
extern fn int handles(NativeWindow* window, WindowHandles* handles) @cname("platform_window_handles");
extern fn void invalidate(NativeWindow* window) @cname("platform_window_invalidate");
extern fn int text_input(NativeWindow* window, TextInput* settings) @cname("platform_window_text_input");
extern fn int key_decision(NativeWindow* window, ulong identity, ulong sequence, int consumed) @cname("platform_window_key_decision");
extern fn int key_text_supported() @cname("platform_key_text_supported");
extern fn ulong ticks() @cname("platform_ticks");
extern fn uint thread_id() @cname("platform_thread_id");
extern fn uint input_fact(uint index) @cname("platform_input_fact");
struct WindowOptions
{
    char[256] title; uint title_length,kind,flags;
    int x,y; uint width,height,min_width,min_height;
    char[128] display; uint display_length;
}
struct WindowState
{
    int x,y; uint width,height;
    int restore_x,restore_y; uint restore_width,restore_height;
    uint dpi,flags; ulong identity,close_sequence;
    char[128] display; uint display_length;
    char[256] title; uint title_length;
    uint awareness;
}
extern fn NativeWindow* open_options(WindowOptions* options) @cname("platform_window_open_options");
extern fn int window_state(NativeWindow* window,WindowState* output) @cname("platform_window_state");
extern fn int window_command(NativeWindow* window,uint command) @cname("platform_window_command");
extern fn int window_title(NativeWindow* window,char* title,uint length) @cname("platform_window_title");
extern fn int window_resize(NativeWindow* window,uint width,uint height) @cname("platform_window_resize");
extern fn int close_decision(NativeWindow* window,ulong identity,ulong sequence,int accept) @cname("platform_window_close_decision");
extern fn uint window_control_fact(uint index) @cname("platform_window_control_fact");
extern fn uint thread_awareness() @cname("platform_window_thread_awareness");
extern fn int window_set_cursor(NativeWindow* window,uint style) @cname("platform_window_set_cursor");
extern fn int window_cursor(NativeWindow* window,uint* style) @cname("platform_window_cursor");
fn bool verify_window_control_abi()
{
    uint[18] expected={(uint)WindowOptions::size,(uint)WindowState::size,(uint)$reflect(WindowOptions.flags).offset,
        (uint)$reflect(WindowOptions.x).offset,(uint)$reflect(WindowOptions.display).offset,(uint)$reflect(WindowState.dpi).offset,
        (uint)$reflect(WindowState.identity).offset,(uint)$reflect(WindowState.display).offset,(uint)$reflect(WindowState.title).offset,64,2,6,(uint)$reflect(WindowState.awareness).offset,4,128,256,4096,8192};
    foreach (i,value : expected) if (window_control_fact((uint)i)!=value) return false;
    return true;
}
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
    (uint)input::Key.C, (uint)input::Key.V, (uint)input::Key.X,
    (uint)$reflect(Event.composition).offset, (uint)CompositionText::size,
    (uint)$reflect(CompositionText.storage).offset,
    input::COMPOSITION_LIMIT, (uint)input::Kind.COMPOSITION_START, (uint)input::Kind.COMPOSITION_UPDATE,
    (uint)input::Kind.COMPOSITION_COMMIT, (uint)input::Kind.COMPOSITION_END,
    (uint)TextInput::size, (uint)TextTarget::size, (uint)$reflect(TextTarget.slot).offset,
    (uint)$reflect(TextInput.x).offset, (uint)$reflect(TextInput.height).offset, (uint)$reflect(TextInput.composing).offset,
    (uint)input::Key.B,
    (uint)input::Key.D,
    (uint)input::Key.E,
    (uint)input::Key.F,
    (uint)input::Key.G,
    (uint)input::Key.H,
    (uint)input::Key.I,
    (uint)input::Key.J,
    (uint)input::Key.K,
    (uint)input::Key.L,
    (uint)input::Key.M,
    (uint)input::Key.N,
    (uint)input::Key.O,
    (uint)input::Key.P,
    (uint)input::Key.Q,
    (uint)input::Key.R,
    (uint)input::Key.S,
    (uint)input::Key.T,
    (uint)input::Key.U,
    (uint)input::Key.W,
    (uint)input::Key.UP,
    (uint)input::Key.DOWN,
    (uint)input::Key.PAGE_UP,
    (uint)input::Key.PAGE_DOWN,
    (uint)input::Key.INSERT,
    (uint)input::Key.PRINT_SCREEN,
    (uint)input::Key.PAUSE,
    (uint)input::Key.CAPS_LOCK,
    (uint)input::Key.NUM_LOCK,
    (uint)input::Key.SCROLL_LOCK,
    (uint)input::Key.DIGIT_0,
    (uint)input::Key.DIGIT_1,
    (uint)input::Key.DIGIT_2,
    (uint)input::Key.DIGIT_3,
    (uint)input::Key.DIGIT_4,
    (uint)input::Key.DIGIT_5,
    (uint)input::Key.DIGIT_6,
    (uint)input::Key.DIGIT_7,
    (uint)input::Key.DIGIT_8,
    (uint)input::Key.DIGIT_9,
    (uint)input::Key.F1,
    (uint)input::Key.F2,
    (uint)input::Key.F3,
    (uint)input::Key.F4,
    (uint)input::Key.F5,
    (uint)input::Key.F6,
    (uint)input::Key.F7,
    (uint)input::Key.F8,
    (uint)input::Key.F9,
    (uint)input::Key.F10,
    (uint)input::Key.F11,
    (uint)input::Key.F12,
    (uint)input::Key.F13,
    (uint)input::Key.F14,
    (uint)input::Key.F15,
    (uint)input::Key.F16,
    (uint)input::Key.F17,
    (uint)input::Key.F18,
    (uint)input::Key.F19,
    (uint)input::Key.F20,
    (uint)input::Key.F21,
    (uint)input::Key.F22,
    (uint)input::Key.F23,
    (uint)input::Key.F24,
    (uint)input::SUPER,
    (uint)KeyText::size, (uint)$reflect(KeyText.storage).offset, input::KEY_TEXT_LIMIT,
    (uint)input::KeyTextMode.NONE, (uint)input::KeyTextMode.PREVIEW, (uint)input::KeyTextMode.PREFER_CHARACTER, (uint)input::KeyTextMode.REPLAY,
    (uint)input::KeyTicket::size, (uint)$reflect(input::KeyTicket.sequence).offset,
    (uint)$reflect(Event.key_text).offset, (uint)$reflect(Event.key_ticket).offset, (uint)input::Kind.TEXT_BOUNDARY,
    (uint)input::Key.OEM_1, (uint)input::Key.OEM_PLUS, (uint)input::Key.OEM_COMMA, (uint)input::Key.OEM_MINUS, (uint)input::Key.OEM_PERIOD, (uint)input::Key.OEM_2, (uint)input::Key.OEM_3, (uint)input::Key.OEM_4, (uint)input::Key.OEM_5, (uint)input::Key.OEM_6, (uint)input::Key.OEM_7, (uint)input::Key.OEM_8, (uint)input::Key.OEM_102, (uint)input::Key.NUMPAD_0, (uint)input::Key.NUMPAD_1, (uint)input::Key.NUMPAD_2, (uint)input::Key.NUMPAD_3, (uint)input::Key.NUMPAD_4, (uint)input::Key.NUMPAD_5, (uint)input::Key.NUMPAD_6, (uint)input::Key.NUMPAD_7, (uint)input::Key.NUMPAD_8, (uint)input::Key.NUMPAD_9, (uint)input::Key.NUMPAD_MULTIPLY, (uint)input::Key.NUMPAD_ADD, (uint)input::Key.NUMPAD_SEPARATOR, (uint)input::Key.NUMPAD_SUBTRACT, (uint)input::Key.NUMPAD_DECIMAL, (uint)input::Key.NUMPAD_DIVIDE, (uint)input::Key.NUMPAD_ENTER, (uint)input::Key.MODIFIER_SHIFT, (uint)input::Key.MODIFIER_CONTROL, (uint)input::Key.MODIFIER_ALT, (uint)input::Key.MODIFIER_SUPER, (uint)input::Key.MODIFIER_FUNCTION, (uint)input::Key.CONTEXT_MENU, (uint)input::FUNCTION, (uint)input::Key.ABNT_C1, (uint)input::Kind.KEYBOARD_LAYOUT, (uint)input::Kind.MODIFIERS_CHANGED, (uint)input::Kind.MODIFIERS_SYNC, (uint)input::Kind.WHEEL_HORIZONTAL, (uint)$reflect(Event.button).offset, (uint)$reflect(Event.pressed_button).offset, (uint)$reflect(Event.click_count).offset, (uint)input::Kind.LEAVE, (uint)input::MouseButton.NONE, (uint)input::MouseButton.LEFT, (uint)input::MouseButton.RIGHT, (uint)input::MouseButton.MIDDLE, (uint)input::MouseButton.BACK, (uint)input::MouseButton.FORWARD,
    (uint)$reflect(Event.file_window).offset,(uint)$reflect(Event.file_session).offset,(uint)$reflect(Event.file_first).offset,(uint)$reflect(Event.file_count).offset,
    (uint)$reflect(Input.file_count).offset,(uint)$reflect(Input.file_spans).offset,(uint)$reflect(Input.file_bytes).offset,input::FILE_PATH_COUNT,input::FILE_BYTES,input::FILE_PATH_LIMIT,
    (uint)input::Kind.FILE_ENTER,(uint)input::Kind.FILE_PENDING,(uint)input::Kind.FILE_SUBMIT,(uint)input::Kind.FILE_EXIT,(uint)input::Kind.PREFERENCES_CHANGED,
    (uint)Scroll::size,(uint)$reflect(Event.scroll).offset,(uint)$reflect(Scroll.unit).offset,(uint)$reflect(Scroll.x).offset,(uint)$reflect(Scroll.y).offset,(uint)$reflect(Scroll.touch_phase).offset,(uint)$reflect(Scroll.source).offset,(uint)$reflect(Scroll.enabled).offset,
    (uint)input::ScrollUnit.LINES,(uint)input::ScrollUnit.PIXELS,(uint)input::TouchPhase.STARTED,(uint)input::TouchPhase.MOVED,(uint)input::TouchPhase.ENDED,(uint)input::TouchPhase.CANCELLED,(uint)input::ScrollSource.POINTER,(uint)input::ScrollSource.TOUCH,2
};
fn bool verify_input_abi()
{
    foreach (index, value : INPUT_FACTS) if (input_fact((uint)index) != value) return false;
    return true;
}
fn input::Event? decode(Event raw)
{
    if(raw.scroll.enabled>1||raw.scroll.unit>1||raw.scroll.touch_phase>3||raw.scroll.source>1)return input::INVALID_EVENT~;
    if (raw.kind < 1 || raw.kind > (uint)input::Kind.PREFERENCES_CHANGED || raw.key > (uint)input::LAST_KEY || raw.repeat > 1 || raw.button>5 || raw.pressed_button>5 ||
        raw.key_text.mode > (uint)input::KeyTextMode.PREFER_CHARACTER ||
        (raw.modifiers & ~(uint)input::ALL_MODIFIERS)) return input::INVALID_EVENT~;
    bool modifier = raw.kind == (uint)input::Kind.MODIFIERS_CHANGED || raw.kind == (uint)input::Kind.MODIFIERS_SYNC;
    if (modifier && raw.scalar > 1) return input::INVALID_EVENT~;
    input::Event result = {(input::Kind)raw.kind, raw.x, raw.y, raw.delta,
        (input::Key)raw.key, (input::Modifiers)raw.modifiers, (bool)raw.repeat, {raw.width, raw.height}, modifier ? (input::Scalar)0 : (input::Scalar)raw.scalar,
        {raw.composition.length, raw.composition.anchor, raw.composition.caret, raw.composition.storage},
        {(input::KeyTextMode)raw.key_text.mode, raw.key_text.length, raw.key_text.storage}, raw.key_ticket, modifier && raw.scalar != 0,
        (input::MouseButton)raw.button,(input::MouseButton)raw.pressed_button,raw.click_count,raw.file_window,raw.file_session,raw.file_first,raw.file_count,
        {{(input::ScrollUnit)raw.scroll.unit,raw.scroll.x,raw.scroll.y},(input::TouchPhase)raw.scroll.touch_phase,(input::ScrollSource)raw.scroll.source,(bool)raw.scroll.enabled}};
    if (!result.valid()) return input::INVALID_EVENT~;
    return result;
}
fn void? normalize(Input* raw, input::Batch* output)
{
    if (!raw || !output) return input::INVALID_EVENT~;
    if (raw.overflow) return input::OVERFLOW~;
    if (raw.count > input::CAPACITY || raw.width > 16384 || raw.height > 16384 || raw.down > 1 || raw.focused > 1 || raw.dirty > 1) return input::INVALID_EVENT~;
    if (!math::is_finite(raw.mouse_x) || !math::is_finite(raw.mouse_y)) return input::INVALID_EVENT~;
    input::Batch* result = mem::new(input::Batch);
    defer mem::free(result);
    result.size = {raw.width, raw.height}; result.mouse_x = raw.mouse_x; result.mouse_y = raw.mouse_y;
    result.down = (bool)raw.down; result.dirty = (bool)raw.dirty; result.focused = (bool)raw.focused; result.count = raw.count;
    result.files.count=raw.file_count;result.files.used=raw.file_used;result.files.spans=raw.file_spans;result.files.bytes=raw.file_bytes;
    if(!result.files.valid())return input::INVALID_EVENT~;
    for (uint i = 0; i < raw.count; i++){result.storage[i]=decode(raw.events[i])!;input::Event* event=&result.storage[i];if(event.kind==input::Kind.FILE_ENTER&&(event.file_first>result.files.count||event.file_count>result.files.count-event.file_first))return input::INVALID_EVENT~;}
    mem::copy(output,result,input::Batch::size);
}
fn bool? poll_input(NativeWindow* window, bool wait, input::Batch* output, uint timeout_ms = uint::max, void* signal = null)
{
    *output = {};
    Input* raw = mem::new(Input);
    defer mem::free(raw);
    int status = poll_wake(window, (int)wait, timeout_ms, signal, raw);
    if (status == -3) return input::KEY_PENDING~;
    if (status == -1) return input::OVERFLOW~;
    if (status < 0) return input::PLATFORM_ERROR~;
    if (!status) return false;
    normalize(raw, output)!;
    return true;
}
