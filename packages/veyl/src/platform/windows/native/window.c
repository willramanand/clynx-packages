// Win32 window/input adapter only. No wgpu calls, descriptors or GPU ownership.
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <windowsx.h>
#include <stdlib.h>
#include <stddef.h>
#include "window.h"
#include "input_text.h"
#include "input_ime.h"

struct NativeWindow {
    HWND window;
    DWORD thread;
    Input input;
    int closed;
    InputTextDecoder text;
    int composing, input_error;
    TextInput text_input;
    int text_input_configured, ime_available, ime_cancelling, association_ready;
};
_Static_assert(sizeof(InputEvent) == 2100, "C3 event ABI");
_Static_assert(sizeof(Input) == 268836, "C3 Input ABI");
_Static_assert(sizeof(WindowHandles) == 16, "C3 handles ABI");

static int on_thread(NativeWindow* app) {
    return app && app->thread == GetCurrentThreadId();
}
static uint32_t modifiers(void) {
    return (GetKeyState(VK_SHIFT) & 0x8000 ? INPUT_SHIFT : 0U) |
           (GetKeyState(VK_CONTROL) & 0x8000 ? INPUT_CONTROL : 0U) |
           (GetKeyState(VK_MENU) & 0x8000 ? INPUT_ALT : 0U);
}
static void enqueue(NativeWindow* app, InputEvent event) {
    app->input.dirty = 1;
    if (app->input.overflow) return;
    if (app->input.count == INPUT_CAPACITY) { app->input.overflow = 1; return; }
    app->input.events[app->input.count++] = event;
}
static void point_event(NativeWindow* app, uint32_t kind, float x, float y, float delta) {
    InputEvent event = {0};
    event.kind = kind; event.x = x; event.y = y; event.delta = delta;
    event.modifiers = modifiers();
    enqueue(app, event);
}
static void simple_event(NativeWindow* app, uint32_t kind) {
    if (kind == INPUT_CANCEL || kind == INPUT_FOCUS_OUT) app->text.high = 0;
    InputEvent event = {0}; event.kind = kind; enqueue(app, event);
}
static const InputImeApi ime_api = {ImmGetContext, ImmReleaseContext, ImmGetCompositionStringW};
static const InputImeUiApi ime_ui_api = {&ime_api, ImmNotifyIME, ImmSetCandidateWindow, ImmAssociateContextEx};
static void composition_end(NativeWindow* app) {
    if (app->composing) { app->composing = 0; simple_event(app, INPUT_COMPOSITION_END); }
}
static void composition_cancel(NativeWindow* app) {
    int active = app->composing;
    composition_end(app); // Clear authority before synchronous native callbacks.
    if (active) {
        app->ime_cancelling = 1;
        (void)input_ime_cancel(&ime_ui_api, app->window);
        app->ime_cancelling = 0;
    }
}
static uint32_t key_code(WPARAM key) {
    switch (key) {
    case VK_TAB: return INPUT_KEY_TAB;
    case VK_RETURN: return INPUT_KEY_ENTER;
    case VK_SPACE: return INPUT_KEY_SPACE;
    case VK_ESCAPE: return INPUT_KEY_ESCAPE;
    case VK_LEFT: return INPUT_KEY_LEFT;
    case VK_RIGHT: return INPUT_KEY_RIGHT;
    case VK_HOME: return INPUT_KEY_HOME;
    case VK_END: return INPUT_KEY_END;
    case VK_BACK: return INPUT_KEY_BACKSPACE;
    case VK_DELETE: return INPUT_KEY_DELETE;
    case 'A': return INPUT_KEY_A;
    case 'Z': return INPUT_KEY_Z;
    case 'Y': return INPUT_KEY_Y;
    case 'C': return INPUT_KEY_C;
    case 'V': return INPUT_KEY_V;
    case 'X': return INPUT_KEY_X;
    default: return INPUT_KEY_NONE;
    }
}
static void text_events(NativeWindow* app, DecodedText decoded) {
    for (uint32_t i = 0; i < decoded.count; ++i) {
        uint32_t scalar = decoded.scalars[i];
        // Keyboard navigation/control characters are delivered through key events.
        if (scalar < 32 || scalar == 127) continue;
        InputEvent event = {0}; event.kind = INPUT_TEXT;
        event.scalar = scalar; event.modifiers = modifiers();
        enqueue(app, event);
    }
}

static LRESULT CALLBACK window_proc(HWND window, UINT msg, WPARAM wp, LPARAM lp) {
    NativeWindow* app = (NativeWindow*)GetWindowLongPtrW(window, GWLP_USERDATA);
    if (msg == WM_NCCREATE) {
        app = (NativeWindow*)((CREATESTRUCTW*)lp)->lpCreateParams;
        SetWindowLongPtrW(window, GWLP_USERDATA, (LONG_PTR)app);
    }
    if (!app) return DefWindowProcW(window, msg, wp, lp);
    switch (msg) {
    case WM_SIZE: {
        composition_cancel(app);
        app->text.high = 0;
        app->input.width = LOWORD(lp); app->input.height = HIWORD(lp);
        InputEvent event = {0}; event.kind = INPUT_RESIZE;
        event.width = app->input.width; event.height = app->input.height;
        enqueue(app, event); return 0;
    }
    case WM_MOUSEMOVE:
        app->input.mouse_x = (float)GET_X_LPARAM(lp);
        app->input.mouse_y = (float)GET_Y_LPARAM(lp);
        point_event(app, INPUT_MOVE, app->input.mouse_x, app->input.mouse_y, 0); return 0;
    case WM_MOUSEWHEEL: {
        POINT point = { GET_X_LPARAM(lp), GET_Y_LPARAM(lp) };
        if (!ScreenToClient(window, &point)) return 0;
        app->input.mouse_x = (float)point.x; app->input.mouse_y = (float)point.y;
        point_event(app, INPUT_WHEEL, (float)point.x, (float)point.y, (float)GET_WHEEL_DELTA_WPARAM(wp) / WHEEL_DELTA);
        return 0;
    }
    case WM_LBUTTONDOWN:
        composition_cancel(app);
        SetFocus(window);
        SetCapture(window);
        app->input.mouse_x = (float)GET_X_LPARAM(lp);
        app->input.mouse_y = (float)GET_Y_LPARAM(lp);
        app->input.down = 1;
        point_event(app, INPUT_PRESS, app->input.mouse_x, app->input.mouse_y, 0);
        return 0;
    case WM_LBUTTONUP:
        app->input.mouse_x = (float)GET_X_LPARAM(lp);
        app->input.mouse_y = (float)GET_Y_LPARAM(lp);
        app->input.down = 0;
        point_event(app, INPUT_RELEASE, app->input.mouse_x, app->input.mouse_y, 0);
        // ReleaseCapture synchronously sends WM_CAPTURECHANGED. Finish the normal
        // release first so its cancellation path cannot erase an unpolled press.
        ReleaseCapture();
        return 0;
    case WM_CAPTURECHANGED:
        if (app->input.down) {
            app->input.down = 0;
            composition_cancel(app);
            simple_event(app, INPUT_CANCEL);
        }
        return 0;
    case WM_KEYDOWN:
    case WM_KEYUP: {
        uint32_t key = key_code(wp);
        if (!key) break;
        if (msg == WM_KEYDOWN && key == INPUT_KEY_ESCAPE && app->composing) { composition_cancel(app); return 0; }
        if (msg == WM_KEYDOWN && key == INPUT_KEY_TAB) composition_cancel(app);
        if (key == INPUT_KEY_ESCAPE) app->text.high = 0;
        InputEvent event = {0};
        event.kind = msg == WM_KEYDOWN ? INPUT_KEY_DOWN : INPUT_KEY_UP;
        event.key = key; event.modifiers = modifiers();
        event.repeat = msg == WM_KEYDOWN && ((ULONG_PTR)lp & (1ULL << 30)) ? 1U : 0U;
        enqueue(app, event); return 0;
    }
    case WM_CHAR:
        if (app->composing) return 0;
        text_events(app, input_decode_utf16(&app->text, (uint32_t)wp)); return 0;
    case WM_UNICHAR:
        if (wp == UNICODE_NOCHAR) return TRUE;
        if (app->composing) return 0;
        text_events(app, input_decode_scalar(&app->text, (uint32_t)wp)); return 0;
    case WM_IME_SETCONTEXT:
        return DefWindowProcW(window, msg, wp, lp & ~(LPARAM)ISC_SHOWUICOMPOSITIONWINDOW);
    case WM_IME_STARTCOMPOSITION:
        if (app->ime_cancelling || (app->text_input_configured && !app->text_input.target.slot)) return 0;
        app->text.high = 0;
        if (!app->composing) { app->composing = 1; simple_event(app, INPUT_COMPOSITION_START); }
        return 0;
    case WM_IME_COMPOSITION: {
        if (!app->composing) return 0; // Late result after cancellation cannot target a new field.
        if (!lp) { composition_end(app); return 0; }
        InputEvent events[2]; uint32_t count = 0;
        if (!input_ime_collect(&ime_api, window, (DWORD)lp, events, &count)) { app->input_error = 1; return 0; }
        for (uint32_t i = 0; i < count; ++i) enqueue(app, events[i]);
        return 0; // Result is owned above; never synthesize a second WM_CHAR copy.
    }
    case WM_IME_ENDCOMPOSITION: composition_end(app); return 0;
    case WM_IME_CHAR: return 0;
    case WM_IME_NOTIFY:
        if (wp == IMN_OPENCANDIDATE && app->text_input.target.slot && (lp & 1))
            app->ime_available = input_ime_position(&ime_ui_api, window, &app->text_input);
        break;
    case WM_SETFOCUS:
        app->input.focused = 1; simple_event(app, INPUT_FOCUS_IN); return 0;
    case WM_KILLFOCUS:
        composition_cancel(app);
        app->input.focused = 0; app->input.down = 0;
        simple_event(app, INPUT_FOCUS_OUT);
        if (GetCapture() == window) ReleaseCapture();
        return 0;
    case WM_PAINT: {
        PAINTSTRUCT ps;
        BeginPaint(window, &ps); EndPaint(window, &ps);
        app->input.dirty = 1; return 0;
    }
    // The C3 owner retires the GPU surface before destroying its native window.
    case WM_CLOSE: app->closed = 1; return 0;
    case WM_DESTROY: app->closed = 1; app->window = NULL; return 0;
    }
    return DefWindowProcW(window, msg, wp, lp);
}

NativeWindow* platform_window_open(const char* title, uint32_t width, uint32_t height) {
    if (!title || !width || !height || width > 16384 || height > 16384) return NULL;
    NativeWindow* app = calloc(1, sizeof(*app));
    if (!app) return NULL;
    app->thread = GetCurrentThreadId();
    WNDCLASSW wc = {0};
    wc.lpfnWndProc = window_proc;
    wc.hInstance = GetModuleHandleW(NULL);
    wc.lpszClassName = L"GpuiC3Window";
    wc.hCursor = LoadCursor(NULL, IDC_ARROW);
    if (!RegisterClassW(&wc) && GetLastError() != ERROR_CLASS_ALREADY_EXISTS) goto fail;
    RECT bounds = {0, 0, (LONG)width, (LONG)height};
    AdjustWindowRect(&bounds, WS_OVERLAPPEDWINDOW, FALSE);
    app->window = CreateWindowExW(0, wc.lpszClassName, L"GPUI C3", WS_OVERLAPPEDWINDOW,
        CW_USEDEFAULT, CW_USEDEFAULT, bounds.right - bounds.left,
        bounds.bottom - bounds.top, NULL, NULL, wc.hInstance, app);
    if (!app->window) goto fail;
    SetWindowTextA(app->window, title);
    app->input.dirty = 1;
    ShowWindow(app->window, SW_SHOW);
    return app;
fail:
    platform_window_close(app);
    return NULL;
}

void platform_window_close(NativeWindow* app) {
    if (!on_thread(app)) return;
    if (app->window) DestroyWindow(app->window);
    free(app);
}

int platform_window_poll(NativeWindow* app, int wait, Input* input) {
    if (!on_thread(app) || !input) return -2;
    if (app->input.overflow) return -1;
    if (app->input_error) return -2;
    if (app->closed) return 0;
    if (wait && !app->input.dirty && !app->input.count)
        MsgWaitForMultipleObjects(0, NULL, FALSE, INFINITE, QS_ALLINPUT);
    MSG msg;
    while (PeekMessageW(&msg, NULL, 0, 0, PM_REMOVE)) {
        TranslateMessage(&msg); DispatchMessageW(&msg);
        if (app->input.overflow) return -1;
        if (app->input_error) return -2;
    }
    *input = app->input;
    app->input.count = app->input.dirty = 0;
    return !app->closed;
}

int platform_window_handles(NativeWindow* app, WindowHandles* handles) {
    if (!on_thread(app) || !handles || !app->window) return 0;
    handles->instance = GetModuleHandleW(NULL);
    handles->window = app->window;
    return 1;
}

void platform_window_invalidate(NativeWindow* app) { if (on_thread(app)) app->input.dirty = 1; }
int platform_window_text_input(NativeWindow* app, const TextInput* value) {
    if (!on_thread(app) || !app->window || !input_ime_settings_valid(value)) return -1;
    TextInput prior = app->text_input;
    int target_changed = prior.target.tree != value->target.tree || prior.target.generation != value->target.generation || prior.target.slot != value->target.slot;
    if (app->composing && (target_changed || !value->composing)) composition_cancel(app);
    int same = app->text_input_configured && !target_changed && prior.x == value->x && prior.y == value->y &&
        prior.width == value->width && prior.height == value->height && prior.composing == value->composing;
    if (same && app->association_ready) return app->ime_available;
    int association_changed = !app->text_input_configured || !prior.target.slot != !value->target.slot;
    app->text_input = *value; app->text_input_configured = 1; app->ime_available = 0;
    if (association_changed || !app->association_ready) {
        app->association_ready = input_ime_associate(&ime_ui_api, app->window, value->target.slot != 0);
        if (!app->association_ready) return 0;
    }
    if (!value->target.slot) return 0;
    app->ime_available = input_ime_position(&ime_ui_api, app->window, value);
    return app->ime_available;
}
uint64_t platform_ticks(void) { return GetTickCount64(); }
uint32_t platform_thread_id(void) { return GetCurrentThreadId(); }
uint32_t platform_input_fact(uint32_t index) {
    static const uint32_t facts[] = {
        sizeof(InputEvent), sizeof(Input), offsetof(InputEvent, x), offsetof(InputEvent, y),
        offsetof(InputEvent, delta), offsetof(InputEvent, key), offsetof(InputEvent, modifiers),
        offsetof(InputEvent, repeat), offsetof(InputEvent, width), offsetof(InputEvent, height),
        offsetof(Input, mouse_x), offsetof(Input, down), offsetof(Input, dirty), offsetof(Input, count),
        offsetof(Input, overflow), offsetof(Input, focused), offsetof(Input, events), INPUT_CAPACITY,
        INPUT_MOVE, INPUT_PRESS, INPUT_RELEASE, INPUT_WHEEL, INPUT_CANCEL, INPUT_KEY_DOWN,
        INPUT_KEY_UP, INPUT_FOCUS_IN, INPUT_FOCUS_OUT, INPUT_RESIZE,
        INPUT_KEY_NONE, INPUT_KEY_TAB, INPUT_KEY_ENTER, INPUT_KEY_SPACE, INPUT_KEY_ESCAPE,
        INPUT_SHIFT, INPUT_CONTROL, INPUT_ALT
        , offsetof(InputEvent, scalar), INPUT_TEXT,
        INPUT_KEY_LEFT, INPUT_KEY_RIGHT, INPUT_KEY_HOME, INPUT_KEY_END,
        INPUT_KEY_BACKSPACE, INPUT_KEY_DELETE, INPUT_KEY_A, INPUT_KEY_Z, INPUT_KEY_Y,
        INPUT_KEY_C, INPUT_KEY_V, INPUT_KEY_X,
        offsetof(InputEvent, composition), sizeof(CompositionText), offsetof(CompositionText, storage),
        INPUT_COMPOSITION_LIMIT, INPUT_COMPOSITION_START, INPUT_COMPOSITION_UPDATE,
        INPUT_COMPOSITION_COMMIT, INPUT_COMPOSITION_END,
        sizeof(TextInput), sizeof(TextTarget), offsetof(TextTarget, slot), offsetof(TextInput, x),
        offsetof(TextInput, height), offsetof(TextInput, composing)
    };
    return index < sizeof(facts) / sizeof(facts[0]) ? facts[index] : UINT32_MAX;
}
