// Win32 window/input adapter only. No wgpu calls, descriptors or GPU ownership.
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <windowsx.h>
#include <stdlib.h>
#include <stddef.h>
#include <wchar.h>
#include "window.h"
#include "input_text.h"
#include "input_ime.h"
#include "input_keys.h"
#include "input_wait.h"
#include "input_key_text.h"
#include "keyboard_map.h"
#include "input_modifiers.h"
#include "input_wheel.h"
#include "input_pointer.h"
#include "window_modal.h"
#include "window_drop.h"
#include "window_preferences.h"
#include "window_session.h"
#include "window_power.h"
#include "app_facade.h"

struct NativeWindow {
    HWND window;
    DWORD thread;
    Input input;
    int closed;
    InputTextDecoder text;
    int composing, input_error;
    TextInput text_input;
    int text_input_configured, ime_available, ime_cancelling, association_ready;
    uint64_t identity, key_sequence, pending_key, dispatch_key;
    MSG key_message;
    KeyText key_preview;
    int key_dead, dead_key;
    InputModifiers modifiers;
    WindowOptions options;
    struct NativeWindow* next_owned;
    HWND parent_window;
    uint64_t parent_identity, close_sequence, pending_close;
    int parent_was_enabled,parent_disabled,fullscreen,pending_show;
    uint32_t initial_state;int initial_pending;
    DWORD fullscreen_style,fullscreen_exstyle;
    WINDOWPLACEMENT fullscreen_placement;
    WindowState fullscreen_client;
    UINT dpi;
    InputPointer pointer;
    InputWheelSettings wheel;
    int cursor_hovered,cursor_nonclient;
    uint32_t cursor_style; HCURSOR cursor_handle;
    WindowChromeLayout chrome_layout;WindowFrameStatus frame_appearance;
    WindowBackgroundStatus background;
    uint32_t chrome_hover,chrome_pressed;int chrome_ready;
    WindowModal modal;
    WindowDrop* file_drop;uint64_t file_drop_sequence;uint32_t file_drop_error;
    const void* a11y_provider; A11yMessage a11y_message; A11yRelease a11y_release;
    uint64_t a11y_generation,a11y_serial;
    void* prompt_owner;void (*prompt_cancel)(void*);void (*prompt_close)(void*);
};
_Static_assert(sizeof(InputEvent) == 2448, "C3 event ABI");
_Static_assert(sizeof(Input) == 379184, "C3 Input ABI");
_Static_assert(sizeof(WindowHandles) == 16, "C3 handles ABI");

static int on_thread(NativeWindow* app) {
    return app && app->thread == GetCurrentThreadId();
}
#include "window_chrome.h"
#include "window_background.h"
static void cancel_window_prompts(NativeWindow* app);
#include "window_control_impl.h"
#include "window_cursor_visibility.h"
#include "window_cursor.h"
#include "window_accessibility.h"
static volatile LONG64 window_identity;
static volatile LONG identity_exhausted;
static __declspec(thread) int thread_quit_requested;
static __declspec(thread) WindowModalCoordinator modal_coordinator;
static WindowModalApi modal_api(void){
    WindowModalApi api={SetTimer,KillTimer,IsWindowVisible,IsIconic,GetClientRect,GetDpiForWindow,PostMessageW};return api;
}
static void cancel_window_prompts(NativeWindow* app){
    if(app->prompt_owner)app->prompt_cancel(app->prompt_owner);
    for(NativeWindow* child=owned_windows;child;child=child->next_owned)
        if(child!=app && child->parent_window==app->window && child->parent_identity==app->identity)cancel_window_prompts(child);
}
static void quiesce_window_prompts(NativeWindow* app){
    app->closed=1;WindowModalApi api=modal_api();(void)window_modal_end(&api,&app->modal,app->window);
    retire_accessibility(app,app->window);
    for(NativeWindow* child=owned_windows;child;child=child->next_owned)
        if(child!=app && child->parent_window==app->window && child->parent_identity==app->identity)quiesce_window_prompts(child);
}
static void close_window_prompts(NativeWindow* app){
    // DestroyWindow also destroys owned children. Retire every descendant's
    // callbacks and dialogs while all of their HWNDs still exist.
    for(NativeWindow* child=owned_windows;child;child=child->next_owned)
        if(child!=app && child->parent_window==app->window && child->parent_identity==app->identity)close_window_prompts(child);
    if(app->prompt_owner){void* owner=app->prompt_owner;app->prompt_owner=NULL;app->prompt_close(owner);}
}
int platform_key_text_supported(void) {
    // Flag 4 is defined from Windows 10 1607. Query the real OS version without
    // relying on an application compatibility manifest or changing any setting.
    typedef LONG (WINAPI *VersionFn)(OSVERSIONINFOW*);
    HMODULE module = GetModuleHandleW(L"ntdll.dll");
    FARPROC address = module ? GetProcAddress(module, "RtlGetVersion") : NULL;
    if (!address) return 0;
    VersionFn version;
    _Static_assert(sizeof(version) == sizeof(address), "Windows function pointer size");
    memcpy(&version, &address, sizeof(version));
    OSVERSIONINFOW value = {0}; value.dwOSVersionInfoSize = sizeof(value);
    return version(&value) >= 0 && (value.dwMajorVersion > 10 ||
        (value.dwMajorVersion == 10 && value.dwBuildNumber >= 14393));
}
int platform_keyboard_snapshot(KeyboardSnapshot* output) {
    if (!platform_key_text_supported()) return 0;
    const KeyboardMapApi api = {GetKeyboardLayout, GetKeyboardLayoutNameW, MapVirtualKeyExW, ToUnicodeEx};
    return keyboard_map_capture(&api, output);
}
uint32_t platform_keyboard_fact(uint32_t index) {
    static const uint32_t facts[] = {
        sizeof(KeyboardLabel), sizeof(KeyboardEntry), sizeof(KeyboardSnapshot),
        offsetof(KeyboardLabel, storage), offsetof(KeyboardEntry, flags), offsetof(KeyboardEntry, plain),
        offsetof(KeyboardEntry, shifted), offsetof(KeyboardSnapshot, count), offsetof(KeyboardSnapshot, entries),
        KEYBOARD_MAP_LIMIT, KEYBOARD_LABEL_LIMIT
    };
    return index < sizeof(facts) / sizeof(facts[0]) ? facts[index] : UINT32_MAX;
}
static uint32_t modifiers(void) {
    return (GetKeyState(VK_SHIFT) & 0x8000 ? INPUT_SHIFT : 0U) |
           (GetKeyState(VK_CONTROL) & 0x8000 ? INPUT_CONTROL : 0U) |
           (GetKeyState(VK_MENU) & 0x8000 ? INPUT_ALT : 0U) |
           ((GetKeyState(VK_LWIN) & 0x8000) || (GetKeyState(VK_RWIN) & 0x8000) ? INPUT_SUPER : 0U);
}
static void enqueue(NativeWindow* app, InputEvent event) {
    app->input.dirty = 1;
    if (app->input.overflow) return;
    if(app->input.count&&event.kind==INPUT_PREFERENCES_CHANGED&&app->input.events[app->input.count-1].kind==INPUT_PREFERENCES_CHANGED)return;
    if(app->input.count&&event.kind==INPUT_FILE_PENDING){InputEvent* previous=&app->input.events[app->input.count-1];if(previous->kind==INPUT_FILE_PENDING&&previous->file_window==event.file_window&&previous->file_session==event.file_session){*previous=event;return;}}
    if (app->input.count && input_pointer_coalesces(&app->input.events[app->input.count-1],&event)) {
        app->input.events[app->input.count-1]=event; return;
    }
    if (app->input.count == INPUT_CAPACITY) { app->input.overflow = 1; return; }
    app->input.events[app->input.count++] = event;
}
static void simple_event(NativeWindow* app, uint32_t kind) {
    if (kind == INPUT_CANCEL || kind == INPUT_FOCUS_OUT) app->text.high = 0;
    InputEvent event = {0}; event.kind = kind; enqueue(app, event);
}
static void modifiers_event(NativeWindow* app, int sync) {
    InputEvent event = {0};
    int result = input_modifiers_change(&GetKeyState, &app->modifiers, sync, &event);
    if (result < 0) app->input_error = 1;
    else if (result) enqueue(app, event);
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
    LRESULT session_result;
    if(window_session_message(msg,wp,&thread_quit_requested,&session_result))return session_result;
    if(msg==WM_DESTROY||msg==WM_NCDESTROY)(void)window_drop_disable(&app->file_drop);
    if(msg==WM_CLOSE||msg==WM_DESTROY||msg==WM_NCDESTROY){WindowModalApi api=modal_api();(void)window_modal_end(&api,&app->modal,window);}
    if(!app->closed&&window_preferences_message(msg,wp,lp))simple_event(app,INPUT_PREFERENCES_CHANGED);
    if (accessibility_wake(app,window,msg,wp,lp)) return 0;
    if (app->a11y_provider && app->a11y_message) {
        intptr_t result=0;
        int handled=app->a11y_message(app->a11y_provider,msg,(uintptr_t)wp,(intptr_t)lp,&result);
        if (msg==WM_NCDESTROY) retire_accessibility(app,window);
        if (handled>0) return (LRESULT)result;
        if (handled<0) app->input.dirty=1;
    }
    {
        WindowModalApi api=modal_api();
        int allowed=!app->closed&&!app->pending_close&&!app->pending_key&&!app->dispatch_key&&!app->input_error&&!app->input.overflow;
        if(window_modal_message(&api,&app->modal,&modal_coordinator,window,msg,wp,allowed))return 0;
    }
    if(app->options.flags&WINDOW_CLIENT_CHROME){
        LRESULT chrome_result=0;WindowChromeApi chrome_calls=chrome_api();
        if(chrome_message(&chrome_calls,app,msg,wp,lp,&chrome_result))return chrome_result;
    }
    switch (msg) {
    case WM_GETMINMAXINFO: {
        if (!app->options.min_width || !lp) break;
        RECT minimum={0,0,(LONG)app->options.min_width,(LONG)app->options.min_height};
        DWORD style=(DWORD)GetWindowLongPtrW(window,GWL_STYLE),ex=(DWORD)GetWindowLongPtrW(window,GWL_EXSTYLE);
        if (adjust_client_rect(&app->options,&minimum,style,ex,app->dpi ? app->dpi : window_dpi(window))) {
            MINMAXINFO* info=(MINMAXINFO*)lp;
            info->ptMinTrackSize.x=minimum.right-minimum.left; info->ptMinTrackSize.y=minimum.bottom-minimum.top;
        }
        return 0;
    }
    case WM_DPICHANGED: {
        UINT dpi=LOWORD(wp); if (!dpi || dpi>9600 || !lp) break;
        RECT bounds=*(RECT*)lp;
        if (IsZoomed(window)) {
            MONITORINFO monitor={0}; monitor.cbSize=sizeof(monitor);
            if (GetMonitorInfoW(MonitorFromWindow(window,MONITOR_DEFAULTTONEAREST),&monitor)) bounds=monitor.rcWork;
        }
        app->dpi=dpi;
        // WM_SIZE can be absent (including unchanged extents). Refresh the
        // actual client size independently before the next surface/UI frame.
        // These remain caller Win32 coordinates; no logical UI scale is applied.
        int64_t width=(int64_t)bounds.right-bounds.left,height=(int64_t)bounds.bottom-bounds.top;
        app->input.dirty=1;
        if (width<=0 || height<=0 || width>65535 || height>65535 ||
            !SetWindowPos(window,NULL,bounds.left,bounds.top,(int)width,(int)height,SWP_NOZORDER|SWP_NOACTIVATE)) {
            app->input_error=1; return 0;
        }
        RECT client;
        if (!GetClientRect(window,&client) || client.right<0 || client.bottom<0 || client.right>16384 || client.bottom>16384) {
            app->input_error=1; return 0;
        }
        if (app->input.width!=(uint32_t)client.right || app->input.height!=(uint32_t)client.bottom) {
            composition_cancel(app); app->text.high=0;
            app->input.width=(uint32_t)client.right; app->input.height=(uint32_t)client.bottom;
            InputEvent event={0}; event.kind=INPUT_RESIZE;
            event.width=app->input.width; event.height=app->input.height; enqueue(app,event);
        }
        return 0;
    }
    case WM_MOVE: case WM_DISPLAYCHANGE: case WM_SHOWWINDOW: case WM_ACTIVATE:
        app->input.dirty=1; break;
    case WM_SIZE: {
        composition_cancel(app);
        app->text.high = 0;
        app->input.width = LOWORD(lp); app->input.height = HIWORD(lp);
        InputEvent event = {0}; event.kind = INPUT_RESIZE;
        event.width = app->input.width; event.height = app->input.height;
        enqueue(app, event); return 0;
    }
    case WM_MOUSEMOVE: {
        window_restore_cursor(app);
        app->cursor_hovered=1;app->cursor_nonclient=0;
        int already_inside=app->pointer.inside;
        if (!app->pointer.tracking) {
            TRACKMOUSEEVENT track={sizeof(track),TME_LEAVE,window,HOVER_DEFAULT};
            // Upstream treats tracking failure as best effort; retry on next move.
            app->pointer.tracking=TrackMouseEvent(&track)!=FALSE;
        }
        RECT client; int x=GET_X_LPARAM(lp),y=GET_Y_LPARAM(lp);
        app->pointer.inside=GetClientRect(window,&client) && x>=0 && y>=0 && x<client.right && y<client.bottom;
        uint32_t pressed=input_pointer_pressed(wp);
        // C3 transports hover entry through MOVE (source has a separate
        // hovered-status callback). Re-entry must reach retained hit testing.
        if (!pressed && already_inside && app->input.mouse_x==(float)x && app->input.mouse_y==(float)y) return 0;
        app->input.mouse_x=(float)x; app->input.mouse_y=(float)y;
        InputEvent event={0}; event.kind=INPUT_MOVE; event.x=(float)x; event.y=(float)y;
        event.pressed_button=pressed; event.modifiers=modifiers(); enqueue(app,event); return 0;
    }
    case WM_NCMOUSEMOVE: {
        if(!app->cursor_nonclient){TRACKMOUSEEVENT track={sizeof(track),TME_LEAVE|TME_NONCLIENT,window,HOVER_DEFAULT};app->cursor_nonclient=TrackMouseEvent(&track)!=FALSE;}
        app->cursor_hovered=1;window_restore_cursor(app);break;
    }
    case WM_MOUSELEAVE: case WM_NCMOUSELEAVE: {
        window_cursor_leave();app->cursor_hovered=app->cursor_nonclient=0;
        app->pointer.tracking=app->pointer.inside=0;
        InputEvent event={0}; event.kind=INPUT_LEAVE; event.x=app->input.mouse_x; event.y=app->input.mouse_y;
        event.modifiers=modifiers(); enqueue(app,event); return 0;
    }
    case WM_SETTINGCHANGE:
        if (wp==29 || wp==30 || wp==32) input_pointer_settings(&app->pointer,wp);
        if(wp)input_wheel_settings_update(&app->wheel,&SystemParametersInfoW,(UINT)wp);
        break;
    case WM_SETCURSOR: {
        UINT hit=LOWORD(lp);
        if((app->options.flags&WINDOW_CLIENT_CHROME)&&hit!=HTCLIENT)break;
        if (!IsWindowEnabled(window) || hit==HTLEFT || hit==HTRIGHT || hit==HTTOP || hit==HTTOPLEFT ||
            hit==HTTOPRIGHT || hit==HTBOTTOM || hit==HTBOTTOMLEFT || hit==HTBOTTOMRIGHT) break;
        SetCursor(window_cursor_visible ? app->cursor_handle : NULL); return TRUE;
    }
    case WM_MOUSEWHEEL: case WM_MOUSEHWHEEL: {
        InputEvent event;
        if (input_wheel_event_scaled(&app->wheel,&ScreenToClient, window, msg, wp, lp, modifiers(), &event)) {
            app->input.mouse_x = event.x; app->input.mouse_y = event.y;
            enqueue(app, event);
        }
        return 0;
    }
    case WM_LBUTTONDOWN: case WM_RBUTTONDOWN: case WM_MBUTTONDOWN: case WM_XBUTTONDOWN: {
        uint32_t button=msg==WM_LBUTTONDOWN ? INPUT_BUTTON_LEFT : msg==WM_RBUTTONDOWN ? INPUT_BUTTON_RIGHT :
            msg==WM_MBUTTONDOWN ? INPUT_BUTTON_MIDDLE : HIWORD(wp)==XBUTTON1 ? INPUT_BUTTON_BACK : HIWORD(wp)==XBUTTON2 ? INPUT_BUTTON_FORWARD : 0;
        if (!button) return TRUE;
        InputEvent event={0}; event.kind=INPUT_PRESS; event.button=button;
        event.x=(float)GET_X_LPARAM(lp); event.y=(float)GET_Y_LPARAM(lp); event.modifiers=modifiers();
        if (!input_pointer_click(&app->pointer,button,GET_X_LPARAM(lp),GET_Y_LPARAM(lp),GetTickCount64(),&event.click_count)) {
            app->input_error=1; return 0;
        }
        if (button==INPUT_BUTTON_LEFT) { composition_cancel(app); SetFocus(window); }
        SetCapture(window);
        app->input.mouse_x=event.x; app->input.mouse_y=event.y;
        app->pointer.held|=1U<<(button-1); app->input.down=(app->pointer.held&1)!=0;
        enqueue(app,event); return msg==WM_XBUTTONDOWN ? TRUE : 0;
    }
    case WM_LBUTTONUP: case WM_RBUTTONUP: case WM_MBUTTONUP: case WM_XBUTTONUP: {
        uint32_t button=msg==WM_LBUTTONUP ? INPUT_BUTTON_LEFT : msg==WM_RBUTTONUP ? INPUT_BUTTON_RIGHT :
            msg==WM_MBUTTONUP ? INPUT_BUTTON_MIDDLE : HIWORD(wp)==XBUTTON1 ? INPUT_BUTTON_BACK : HIWORD(wp)==XBUTTON2 ? INPUT_BUTTON_FORWARD : 0;
        if (!button) return TRUE;
        InputEvent event={0}; event.kind=INPUT_RELEASE; event.button=button; event.click_count=app->pointer.count;
        event.x=(float)GET_X_LPARAM(lp); event.y=(float)GET_Y_LPARAM(lp); event.modifiers=modifiers();
        app->input.mouse_x=event.x; app->input.mouse_y=event.y;
        app->pointer.held&=~(1U<<(button-1)); app->input.down=(app->pointer.held&1)!=0; enqueue(app,event);
        // ReleaseCapture synchronously sends WM_CAPTURECHANGED. Finish the normal
        // release first so its cancellation path cannot erase an unpolled press.
        ReleaseCapture();
        return msg==WM_XBUTTONUP ? TRUE : 0;
    }
    case WM_CAPTURECHANGED:
        if (app->pointer.held || app->input.down) {
            app->pointer.held=0;
            app->input.down = 0;
            composition_cancel(app);
            simple_event(app, INPUT_CANCEL);
        }
        return 0;
    case WM_KEYDOWN:
    case WM_KEYUP:
    case WM_SYSKEYDOWN:
    case WM_SYSKEYUP: {
        if (wp > 255) break;
        int system = msg == WM_SYSKEYDOWN || msg == WM_SYSKEYUP;
        if (system && input_reserved_system_key((uint32_t)wp)) {
            // A reserved shortcut is other input even though its key is left to
            // DefWindowProc. Reconcile so releasing Alt cannot become a tap.
            if (msg == WM_SYSKEYDOWN) modifiers_event(app, 1);
            break;
        }
        if (input_modifier_message((uint32_t)wp)) { modifiers_event(app, 0); return 0; }
        if (wp == VK_CAPITAL) modifiers_event(app, 0);
        int down = msg == WM_KEYDOWN || msg == WM_SYSKEYDOWN;
        uint32_t key = input_key_message((uint32_t)wp, (uint32_t)(((ULONG_PTR)lp >> 24) & 1));
        if (!key) break;
        if (down && key == INPUT_KEY_ESCAPE && app->composing) { composition_cancel(app); return 0; }
        if (down && key == INPUT_KEY_TAB) composition_cancel(app);
        if (key == INPUT_KEY_ESCAPE) app->text.high = 0;
        InputEvent event = {0};
        event.kind = down ? INPUT_KEY_DOWN : INPUT_KEY_UP;
        event.key = key; event.modifiers = modifiers();
        if (system && ((ULONG_PTR)lp & (1ULL << 29))) event.modifiers |= INPUT_ALT;
        event.repeat = down && ((ULONG_PTR)lp & (1ULL << 30)) ? 1U : 0U;
        if (down && app->dispatch_key) {
            event.key_ticket.window = app->identity; event.key_ticket.sequence = app->dispatch_key;
            event.key_text = app->key_preview;
        }
        enqueue(app, event); return 0;
    }
    case WM_CHAR:
        if (app->composing) return 0;
        text_events(app, input_decode_utf16(&app->text, (uint32_t)wp)); return 0;
    case WM_UNICHAR:
        if (wp == UNICODE_NOCHAR) return TRUE;
        if (app->composing) return 0;
        text_events(app, input_decode_scalar(&app->text, (uint32_t)wp)); return 0;
    case WM_DEADCHAR:
    case WM_SYSDEADCHAR:
        simple_event(app, INPUT_TEXT_BOUNDARY); return 0;
    case WM_INPUTLANGCHANGE:
        composition_cancel(app); app->text.high = 0; app->dead_key = 0;
        keyboard_layout_serial++; simple_event(app, INPUT_KEYBOARD_LAYOUT); break;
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
        app->input.focused = 1; simple_event(app, INPUT_FOCUS_IN); modifiers_event(app, 1); return 0;
    case WM_KILLFOCUS:
        composition_cancel(app);
        app->input.focused = 0; app->input.down = 0; app->pointer.held=0;
        app->modifiers.initialized = 0;
        simple_event(app, INPUT_FOCUS_OUT);
        if (GetCapture() == window) ReleaseCapture();
        return 0;
    case WM_PAINT: {
        PAINTSTRUCT ps;
        BeginPaint(window, &ps); EndPaint(window, &ps);
        app->input.dirty = 1; return 0;
    }
    // The C3 owner retires the GPU surface before destroying its native window.
    case WM_CLOSE:
        if (app->options.flags & WINDOW_CLOSE_REQUESTS) {
            if (!app->pending_close) {
                if (app->close_sequence==UINT64_MAX) { app->input_error=1; return 0; }
                app->pending_close=++app->close_sequence;
            }
            app->input.dirty=1;
        } else {app->closed=1;cancel_window_prompts(app);}
        return 0;
    case WM_DESTROY:
        app->closed=1; app->pending_close=0; retire_modal_parent(app); app->window=NULL; return 0;
    }
    return DefWindowProcW(window, msg, wp, lp);
}

NativeWindow* platform_window_open(const char* title, uint32_t width, uint32_t height) {
    if (!title) return NULL;
    size_t length=strnlen(title,256); if (length>=256) return NULL;
    WindowOptions options={0}; memcpy(options.title,title,length); options.title_length=(uint32_t)length;
    options.width=width; options.height=height; options.flags=WINDOW_RESIZABLE|WINDOW_MINIMIZABLE|WINDOW_SHOW|WINDOW_FOCUS|WINDOW_TITLEBAR;
    return platform_window_open_options(&options);
}
NativeWindow* platform_window_open_options(const WindowOptions* options) {
    if (!native_options_valid(options)) return NULL;
    HMONITOR selected=select_monitor(options);
    if (options->display_length && !selected) return NULL;
    NativeWindow* app = calloc(1, sizeof(*app));
    if (!app) return NULL;
    if (InterlockedCompareExchange(&identity_exhausted, 0, 0)) { free(app); return NULL; }
    LONG64 identity = InterlockedIncrement64(&window_identity);
    if (identity <= 0) { InterlockedExchange(&identity_exhausted, 1); free(app); return NULL; }
    app->identity = (uint64_t)identity;
    app->thread = GetCurrentThreadId();
    app->options=*options; app->pending_show=SW_SHOWNORMAL;
    app->initial_state=(options->flags>>12)&3U;app->initial_pending=1;
    input_pointer_settings(&app->pointer,0);
    input_wheel_settings_update(&app->wheel,&SystemParametersInfoW,0);
    app->cursor_handle=window_stock_cursor(0);
    if (!app->cursor_handle) { free(app); return NULL; }
    WNDCLASSW wc = {0};
    wc.lpfnWndProc = window_proc;
    wc.hInstance = GetModuleHandleW(NULL);
    wc.lpszClassName = L"GpuiC3Window";
    wc.hCursor = LoadCursor(NULL, IDC_ARROW);
    if (!RegisterClassW(&wc) && GetLastError() != ERROR_CLASS_ALREADY_EXISTS) goto fail;
    RECT bounds = {0, 0, (LONG)options->width, (LONG)options->height};
    wchar_t wide_title[256];
    if (!native_title(options->title,options->title_length,wide_title,256)) goto fail;
    DWORD style=option_style(options),exstyle=option_ex_style(options);
    if (!adjust_client_rect(options,&bounds,style,exstyle,96)) goto fail;
    int x=CW_USEDEFAULT,y=CW_USEDEFAULT;
    if (options->flags & WINDOW_POSITIONED) { x=options->x+bounds.left; y=options->y+bounds.top; }
    else if (selected) {
        MONITORINFO monitor={0}; monitor.cbSize=sizeof(monitor);
        if (!GetMonitorInfoW(selected,&monitor)) goto fail;
        x=monitor.rcWork.left; y=monitor.rcWork.top;
    }
    if (options->kind==WINDOW_DIALOG) {
        NativeWindow* parent=registered_window(GetActiveWindow(),0);
        if (parent) {
            app->parent_window=parent->window; app->parent_identity=parent->identity;
            app->parent_was_enabled=IsWindowEnabled(parent->window)!=0;
            if (app->parent_was_enabled) { EnableWindow(parent->window,FALSE); app->parent_disabled=1; }
        }
    }
    app->window=CreateWindowExW(exstyle,wc.lpszClassName,wide_title,style,x,y,bounds.right-bounds.left,
        bounds.bottom-bounds.top,app->parent_window,NULL,wc.hInstance,app);
    if (!app->window) goto fail;
    app->dpi=window_dpi(app->window);
    app->next_owned=owned_windows; owned_windows=app;
    if (options->flags & WINDOW_POSITIONED) {
        RECT final_bounds={0,0,(LONG)options->width,(LONG)options->height};
        if (!adjust_client_rect(options,&final_bounds,style,exstyle,app->dpi) ||
            !SetWindowPos(app->window,NULL,options->x+final_bounds.left,options->y+final_bounds.top,
                final_bounds.right-final_bounds.left,final_bounds.bottom-final_bounds.top,SWP_NOZORDER|SWP_NOACTIVATE)) goto fail;
    } else if (platform_window_resize(app,options->width,options->height)<1) goto fail;
    if((options->flags>>9)&7U){WindowBackgroundStatus background;if(platform_window_background_set(app,(options->flags>>9)&7U,&background)<1)goto fail;}
    if((options->flags&WINDOW_SHOW)&&show_owned_window(app,(options->flags&WINDOW_FOCUS)!=0)<1)goto fail;
    // Hidden creation is not required to produce a size message. Seed the raw
    // client snapshot so the first poll cannot erase a valid hidden viewport.
    RECT client;
    if (!GetClientRect(app->window,&client)) goto fail;
    app->input.width=(uint32_t)client.right; app->input.height=(uint32_t)client.bottom;
    app->input.dirty = 1;
    return app;
fail:
    platform_window_close(app);
    return NULL;
}

void platform_window_close(NativeWindow* app) {
    if (!on_thread(app)) return;
    WindowModalApi api=modal_api();(void)window_modal_end(&api,&app->modal,app->window);
    (void)window_drop_disable(&app->file_drop);
    // Retire parent authority before DestroyWindow can synchronously destroy
    // owned dialogs and invoke their parent-restoration cleanup.
    app->closed=1;
    // Revoke redraw callbacks and mark closing before a sent-message-only wait.
    // The native owner and HWND remain alive until every STA prompt has exited.
    cancel_window_prompts(app);quiesce_window_prompts(app);close_window_prompts(app);
    if (app->window) DestroyWindow(app->window);
    retire_modal_parent(app);
    NativeWindow** cursor=&owned_windows;
    while (*cursor && *cursor!=app) cursor=&(*cursor)->next_owned;
    if (*cursor==app) *cursor=app->next_owned;
    free(app);
}

void* platform_window_prompt_owner(NativeWindow* app,void* (*create)(void*),void (*cancel)(void*),void (*close)(void*)){
    if(!on_thread(app) || app->closed || !app->window || !create || !cancel || !close)return NULL;
    if(app->prompt_owner){if(app->prompt_cancel!=cancel || app->prompt_close!=close)return NULL;return app->prompt_owner;}
    void* owner=create(app->window);if(!owner)return NULL;
    app->prompt_owner=owner;app->prompt_cancel=cancel;app->prompt_close=close;return owner;
}

int platform_window_poll(NativeWindow* app, int wait, Input* input) {
    return platform_window_poll_timeout(app, wait, INFINITE, input);
}
int platform_window_poll_timeout(NativeWindow* app, int wait, uint32_t timeout_ms, Input* input) {
    return platform_window_poll_wake(app, wait, timeout_ms, NULL, input);
}
/* A HWND-filtered pump leaves thread/SDK-helper messages in QS_ALLINPUT. With
 * MWMO_INPUTAVAILABLE these can wake every poll forever. Service only auxiliary
 * messages at the queue front; another GPUI HWND keeps its own key decision. */
static int queued_owned_window(HWND handle) {
    /* A closed-but-not-destroyed HWND still belongs to its C3 owner. */
    for(NativeWindow* current=owned_windows;current;current=current->next_owned)
        if(current->window==handle && on_thread(current))return 1;
    return 0;
}
static int drain_auxiliary_messages(NativeWindow* app) {
    int worked=0;
    for(unsigned n=0;n<64;n++) {
        MSG next, message;
        if(!PeekMessageW(&next,NULL,0,0,PM_NOREMOVE))break;
        if(app->closed||thread_quit_requested||app->input_error||app->input.overflow)break;
        if(next.hwnd==app->window || (next.hwnd && queued_owned_window(next.hwnd)))break;
        /* Select the inspected target/type rather than removing an arbitrary
         * new front message after Peek dispatches nonqueued sent messages. */
        HWND filter=next.hwnd?next.hwnd:(HWND)-1;
        if(!PeekMessageW(&message,filter,next.message,next.message,PM_REMOVE))break;
        if(thread_quit_requested)break;
        worked=1;
        if(message.message==WM_QUIT){thread_quit_requested=1;break;}
        TranslateMessage(&message);DispatchMessageW(&message);
        if(app->closed||thread_quit_requested||app->input_error||app->input.overflow)break;
    }
    return worked;
}
static int window_poll_body(NativeWindow* app, int wait, uint32_t timeout_ms, void* signal, Input* input) {
    const InputKeyTextApi key_text_api = {&GetKeyboardState, &GetKeyboardLayout, &ToUnicodeEx};
    if (!on_thread(app) || !input) return -2;
    if (app->closed || thread_quit_requested) return 0;
    if (app->input.overflow) return -1;
    if (app->input_error) return -2;
    if (app->pending_key) return -3;
    int auxiliary=drain_auxiliary_messages(app);
    // A sent power message may be dispatched by PeekMessage without returning
    // a queued message. Yield to Runtime.poll_events before another wait.
    auxiliary|=power_pending();
    if(app->closed||thread_quit_requested)return 0;
    if(app->input.overflow)return -1;
    if(app->input_error)return -2;
    int waited = signal
        ? input_wait_wake(&MsgWaitForMultipleObjectsEx, wait&&!auxiliary, app->input.dirty, app->input.count, timeout_ms, (HANDLE)signal)
        : input_wait(&MsgWaitForMultipleObjectsEx, wait&&!auxiliary, app->input.dirty, app->input.count, timeout_ms);
    if (!waited) return -2;
    MSG msg;
    // A thread queue contains messages for every native window. Taking a
    // foreign key here would translate it before that window's C3 decision.
    while (PeekMessageW(&msg, app->window, 0, 0, PM_REMOVE)) {
        if(thread_quit_requested)return 0;
        if (msg.message == WM_QUIT) { thread_quit_requested = 1; return 0; }
        int down = msg.message == WM_KEYDOWN || msg.message == WM_SYSKEYDOWN;
        int system_reserved = msg.message == WM_SYSKEYDOWN && input_reserved_system_key((uint32_t)msg.wParam);
        int owned = msg.hwnd == app->window && down && msg.wParam <= 255 && !system_reserved && !input_modifier_message((uint32_t)msg.wParam);
        KeyText preview = {0}; int dead = 0;
        if (owned && !app->composing && platform_key_text_supported()) {
            UINT scan = (UINT)(((ULONG_PTR)msg.lParam >> 16) & 0xff);
            if (!input_key_preview(&key_text_api, (UINT)msg.wParam, scan, app->dead_key, &preview, &dead)) { app->input_error = 1; return -2; }
        }
        if (owned && input_key_code((uint32_t)msg.wParam) && !(app->composing && msg.wParam == VK_ESCAPE)) {
            if (app->key_sequence == UINT64_MAX) { app->input_error = 1; return -2; }
            app->pending_key = ++app->key_sequence; app->key_message = msg;
            app->key_preview = preview; app->key_dead = dead; app->dispatch_key = app->pending_key;
            DispatchMessageW(&msg); app->dispatch_key = 0;
            if(thread_quit_requested)return 0;
            if (app->input.overflow) return -1;
            if (app->input_error) return -2;
            break; // Application decides this key before another native message.
        }
        if (owned && dead) { app->dead_key = 1; simple_event(app, INPUT_TEXT_BOUNDARY); }
        TranslateMessage(&msg); DispatchMessageW(&msg);
        if(thread_quit_requested)return 0;
        if (owned && !dead && preview.length) app->dead_key = 0;
        if (app->input.overflow) return -1;
        if (app->input_error) return -2;
        if (app->closed) break; // WM_DESTROY clears HWND; never resume with NULL filter.
    }
    if(thread_quit_requested)return 0;
    *input = app->input;
    app->input.count = app->input.dirty = 0;app->input.file_count=app->input.file_used=0;
    return !app->closed;
}
int platform_window_poll_wake(NativeWindow* app,int wait,uint32_t timeout_ms,void* signal,Input* input){
    if(!on_thread(app)||!input)return -2;
    if(app->modal.scope||modal_coordinator.running)return -5;
    return window_poll_body(app,wait,timeout_ms,signal,input);
}
int platform_window_poll_modal(NativeWindow* app,int wait,uint32_t timeout_ms,void* signal,Input* input,WindowModalCall call,void* context,uint32_t* modal_error){
    if(!on_thread(app)||!input||!modal_error||!call||!context)return -2;
    *modal_error=0;if(app->closed||!app->window)return 0;
    WindowModalApi api=modal_api();HWND window=app->window;
    if(!window_modal_begin(&api,&app->modal,&modal_coordinator,window,call,context))return -5;
    int result=window_poll_body(app,wait,timeout_ms,signal,input);
    *modal_error=window_modal_end(&api,&app->modal,window);return result;
}
uint32_t platform_window_modal_fact(uint32_t field){
    static const uint32_t facts[]={1,sizeof(WindowModalTick),offsetof(WindowModalTick,revision),WINDOW_MODAL_INTERVAL};
    return field<sizeof(facts)/sizeof(facts[0])?facts[field]:UINT32_MAX;
}
int platform_window_key_decision(NativeWindow* app, uint64_t identity, uint64_t sequence, int consumed) {
    if (!on_thread(app)) return -2;
    if (app->closed || !sequence || identity != app->identity || sequence != app->pending_key || (consumed != 0 && consumed != 1)) return 0;
    MSG message = app->key_message;
    int dead = app->key_dead; uint32_t text_length = app->key_preview.length;
    app->pending_key = 0; app->key_message = (MSG){0}; app->key_preview = (KeyText){0}; app->key_dead = 0;
    if (!consumed) {
        if (dead) app->dead_key = 1;
        TranslateMessage(&message);
        if (!dead && text_length) app->dead_key = 0;
    }
    return 1;
}

int platform_window_handles(NativeWindow* app, WindowHandles* handles) {
    if (!on_thread(app) || !handles || !app->window) return 0;
    handles->instance = GetModuleHandleW(NULL);
    handles->window = app->window;
    return 1;
}

int platform_window_client_extent(NativeWindow* app,uint32_t* width,uint32_t* height) {
    if(!on_thread(app)||!app->window||app->closed||!width||!height)return 0;
    uint32_t w=0,h=0;
    if(!IsIconic(app->window)){
        RECT client;
        if(!GetClientRect(app->window,&client)||client.right<0||client.bottom<0||client.right>16384||client.bottom>16384)return -1;
        w=(uint32_t)client.right;h=(uint32_t)client.bottom;
    }
    *width=w;*height=h;return 1;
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
        offsetof(TextInput, height), offsetof(TextInput, composing),
        INPUT_KEY_B,
        INPUT_KEY_D,
        INPUT_KEY_E,
        INPUT_KEY_F,
        INPUT_KEY_G,
        INPUT_KEY_H,
        INPUT_KEY_I,
        INPUT_KEY_J,
        INPUT_KEY_K,
        INPUT_KEY_L,
        INPUT_KEY_M,
        INPUT_KEY_N,
        INPUT_KEY_O,
        INPUT_KEY_P,
        INPUT_KEY_Q,
        INPUT_KEY_R,
        INPUT_KEY_S,
        INPUT_KEY_T,
        INPUT_KEY_U,
        INPUT_KEY_W,
        INPUT_KEY_ARROW_UP,
        INPUT_KEY_ARROW_DOWN,
        INPUT_KEY_PAGE_UP,
        INPUT_KEY_PAGE_DOWN,
        INPUT_KEY_INSERT,
        INPUT_KEY_PRINT_SCREEN,
        INPUT_KEY_PAUSE,
        INPUT_KEY_CAPS_LOCK,
        INPUT_KEY_NUM_LOCK,
        INPUT_KEY_SCROLL_LOCK,
        INPUT_KEY_DIGIT_0,
        INPUT_KEY_DIGIT_1,
        INPUT_KEY_DIGIT_2,
        INPUT_KEY_DIGIT_3,
        INPUT_KEY_DIGIT_4,
        INPUT_KEY_DIGIT_5,
        INPUT_KEY_DIGIT_6,
        INPUT_KEY_DIGIT_7,
        INPUT_KEY_DIGIT_8,
        INPUT_KEY_DIGIT_9,
        INPUT_KEY_F1,
        INPUT_KEY_F2,
        INPUT_KEY_F3,
        INPUT_KEY_F4,
        INPUT_KEY_F5,
        INPUT_KEY_F6,
        INPUT_KEY_F7,
        INPUT_KEY_F8,
        INPUT_KEY_F9,
        INPUT_KEY_F10,
        INPUT_KEY_F11,
        INPUT_KEY_F12,
        INPUT_KEY_F13,
        INPUT_KEY_F14,
        INPUT_KEY_F15,
        INPUT_KEY_F16,
        INPUT_KEY_F17,
        INPUT_KEY_F18,
        INPUT_KEY_F19,
        INPUT_KEY_F20,
        INPUT_KEY_F21,
        INPUT_KEY_F22,
        INPUT_KEY_F23,
        INPUT_KEY_F24,
        INPUT_SUPER,
        sizeof(KeyText), offsetof(KeyText, storage), INPUT_KEY_TEXT_LIMIT,
        INPUT_KEY_TEXT_NONE, INPUT_KEY_TEXT_PREVIEW, INPUT_KEY_TEXT_PREFER_CHARACTER, INPUT_KEY_TEXT_REPLAY,
        sizeof(KeyTicket), offsetof(KeyTicket, sequence), offsetof(InputEvent, key_text), offsetof(InputEvent, key_ticket), INPUT_TEXT_BOUNDARY,
        INPUT_KEY_OEM_1, INPUT_KEY_OEM_PLUS, INPUT_KEY_OEM_COMMA, INPUT_KEY_OEM_MINUS, INPUT_KEY_OEM_PERIOD, INPUT_KEY_OEM_2, INPUT_KEY_OEM_3, INPUT_KEY_OEM_4, INPUT_KEY_OEM_5, INPUT_KEY_OEM_6, INPUT_KEY_OEM_7, INPUT_KEY_OEM_8, INPUT_KEY_OEM_102, INPUT_KEY_NUMPAD_0, INPUT_KEY_NUMPAD_1, INPUT_KEY_NUMPAD_2, INPUT_KEY_NUMPAD_3, INPUT_KEY_NUMPAD_4, INPUT_KEY_NUMPAD_5, INPUT_KEY_NUMPAD_6, INPUT_KEY_NUMPAD_7, INPUT_KEY_NUMPAD_8, INPUT_KEY_NUMPAD_9, INPUT_KEY_NUMPAD_MULTIPLY, INPUT_KEY_NUMPAD_ADD, INPUT_KEY_NUMPAD_SEPARATOR, INPUT_KEY_NUMPAD_SUBTRACT, INPUT_KEY_NUMPAD_DECIMAL, INPUT_KEY_NUMPAD_DIVIDE, INPUT_KEY_NUMPAD_ENTER, INPUT_KEY_MODIFIER_SHIFT, INPUT_KEY_MODIFIER_CONTROL, INPUT_KEY_MODIFIER_ALT, INPUT_KEY_MODIFIER_SUPER, INPUT_KEY_MODIFIER_FUNCTION, INPUT_KEY_CONTEXT_MENU, INPUT_FUNCTION, INPUT_KEY_ABNT_C1, INPUT_KEYBOARD_LAYOUT, INPUT_MODIFIERS_CHANGED, INPUT_MODIFIERS_SYNC, INPUT_WHEEL_HORIZONTAL, offsetof(InputEvent,button), offsetof(InputEvent,pressed_button), offsetof(InputEvent,click_count), INPUT_LEAVE, INPUT_BUTTON_NONE, INPUT_BUTTON_LEFT, INPUT_BUTTON_RIGHT, INPUT_BUTTON_MIDDLE, INPUT_BUTTON_BACK, INPUT_BUTTON_FORWARD,
        offsetof(InputEvent,file_window),offsetof(InputEvent,file_session),offsetof(InputEvent,file_first),offsetof(InputEvent,file_count),
        offsetof(Input,file_count),offsetof(Input,file_spans),offsetof(Input,file_bytes),32,65536,4096,
        INPUT_FILE_ENTER,INPUT_FILE_PENDING,INPUT_FILE_SUBMIT,INPUT_FILE_EXIT,INPUT_PREFERENCES_CHANGED,
        sizeof(InputScroll),offsetof(InputEvent,scroll),offsetof(InputScroll,unit),offsetof(InputScroll,x),offsetof(InputScroll,y),offsetof(InputScroll,touch_phase),offsetof(InputScroll,source),offsetof(InputScroll,enabled),
        INPUT_SCROLL_LINES,INPUT_SCROLL_PIXELS,INPUT_TOUCH_STARTED,INPUT_TOUCH_MOVED,INPUT_TOUCH_ENDED,INPUT_TOUCH_CANCELLED,INPUT_SCROLL_POINTER,INPUT_SCROLL_TOUCH,2
    };
    return index < sizeof(facts) / sizeof(facts[0]) ? facts[index] : UINT32_MAX;
}
static int file_drop_admit(void* context,uint32_t kind,float x,float y,uint64_t session,const WindowFilePaths* paths){
 NativeWindow* app=(NativeWindow*)context;if(!on_thread(app)||app->closed||!app->window||!session)return 0;
 if(kind<INPUT_FILE_ENTER||kind>INPUT_FILE_EXIT)return 0;
 int replace=app->input.count&&kind==INPUT_FILE_PENDING&&app->input.events[app->input.count-1].kind==INPUT_FILE_PENDING&&app->input.events[app->input.count-1].file_session==session;
 if(app->input.overflow||(!replace&&app->input.count==INPUT_CAPACITY)){app->input.overflow=app->input.dirty=1;return 0;}
 if(kind==INPUT_FILE_ENTER){
  if(!paths||!paths->count||paths->count>32||paths->used>65536||paths->count>32-app->input.file_count||paths->used>65536-app->input.file_used||app->file_drop_sequence==UINT64_MAX||session!=app->file_drop_sequence+1)return 0;
 }else if(paths||session!=app->file_drop_sequence)return 0;
 InputEvent event={.kind=kind,.x=x,.y=y,.file_window=app->identity,.file_session=session};
 if(paths){
  event.file_first=app->input.file_count;event.file_count=paths->count;
  for(uint32_t i=0;i<paths->count;i++){app->input.file_spans[app->input.file_count+i].offset=app->input.file_used+paths->spans[i].offset;app->input.file_spans[app->input.file_count+i].length=paths->spans[i].length;}
  memcpy(app->input.file_bytes+app->input.file_used,paths->bytes,paths->used);app->input.file_count+=paths->count;app->input.file_used+=paths->used;app->file_drop_sequence=session;
 }
 enqueue(app,event);return 1;
}
static WindowDropApi file_drop_api(void){WindowDropApi api={OleInitialize,OleUninitialize,RegisterDragDrop,RevokeDragDrop,ReleaseStgMedium,DragQueryFileW,ScreenToClient,WideCharToMultiByte};return api;}
int platform_window_file_drop_status(NativeWindow* app,WindowFileDropStatus* output){
 if(!on_thread(app)||!app->window||app->closed||!output)return 0;
 WindowFileDropStatus value={1,app->file_drop!=NULL,app->identity,app->file_drop_sequence,app->file_drop?app->file_drop->error:app->file_drop_error,0};*output=value;return 1;
}
int platform_window_file_drop_enable(NativeWindow* app,uint32_t enabled,WindowFileDropStatus* output){
 if(!on_thread(app)||!app->window||app->closed||!output||enabled>1)return 0;
 WindowDropApi api=file_drop_api();int result;
 if(enabled){result=window_drop_enable(&app->file_drop,&api,app->window,app->identity,app->file_drop_sequence,app,&file_drop_admit);}
 else {if(app->file_drop)app->file_drop_error=app->file_drop->error;result=window_drop_disable(&app->file_drop);if(result<0)app->file_drop_error=4;}
 if(result!=1)return result;return platform_window_file_drop_status(app,output);
}
uint32_t platform_window_file_drop_fact(uint32_t field){
 static const uint32_t facts[]={1,sizeof(WindowFileDropStatus),offsetof(WindowFileDropStatus,window),offsetof(WindowFileDropStatus,error),sizeof(WindowFilePaths),sizeof(WindowFileSpan),4096,32,65536};
 return field<sizeof(facts)/sizeof(facts[0])?facts[field]:UINT32_MAX;
}
