// Win32 window/input adapter only. No wgpu calls, descriptors or GPU ownership.
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <windowsx.h>
#include <stdlib.h>
#include <stddef.h>
#include "window.h"

struct NativeWindow {
    HWND window;
    DWORD thread;
    Input input;
    int closed;
};
_Static_assert(sizeof(Input) == 44, "C3 Input ABI");
_Static_assert(sizeof(WindowHandles) == 16, "C3 handles ABI");

static int on_thread(NativeWindow* app) {
    return app && app->thread == GetCurrentThreadId();
}

static LRESULT CALLBACK window_proc(HWND window, UINT msg, WPARAM wp, LPARAM lp) {
    NativeWindow* app = (NativeWindow*)GetWindowLongPtrW(window, GWLP_USERDATA);
    if (msg == WM_NCCREATE) {
        app = (NativeWindow*)((CREATESTRUCTW*)lp)->lpCreateParams;
        SetWindowLongPtrW(window, GWLP_USERDATA, (LONG_PTR)app);
    }
    if (!app) return DefWindowProcW(window, msg, wp, lp);
    switch (msg) {
    case WM_SIZE:
        app->input.width = LOWORD(lp); app->input.height = HIWORD(lp);
        app->input.dirty = 1; return 0;
    case WM_MOUSEMOVE:
        app->input.mouse_x = (float)GET_X_LPARAM(lp);
        app->input.mouse_y = (float)GET_Y_LPARAM(lp);
        app->input.dirty = 1; return 0;
    case WM_MOUSEWHEEL: {
        POINT point = { GET_X_LPARAM(lp), GET_Y_LPARAM(lp) };
        if (!ScreenToClient(window, &point)) return 0;
        app->input.wheel_x = app->input.mouse_x = (float)point.x;
        app->input.wheel_y = app->input.mouse_y = (float)point.y;
        app->input.wheel_delta += (float)GET_WHEEL_DELTA_WPARAM(wp) / WHEEL_DELTA;
        app->input.dirty = 1; return 0;
    }
    case WM_LBUTTONDOWN:
        SetCapture(window);
        app->input.mouse_x = (float)GET_X_LPARAM(lp);
        app->input.mouse_y = (float)GET_Y_LPARAM(lp);
        app->input.pressed = app->input.down = app->input.dirty = 1;
        return 0;
    case WM_LBUTTONUP:
        app->input.mouse_x = (float)GET_X_LPARAM(lp);
        app->input.mouse_y = (float)GET_Y_LPARAM(lp);
        app->input.down = 0;
        app->input.released = app->input.dirty = 1;
        // ReleaseCapture synchronously sends WM_CAPTURECHANGED. Finish the normal
        // release first so its cancellation path cannot erase an unpolled press.
        ReleaseCapture();
        return 0;
    case WM_CAPTURECHANGED:
        if (app->input.down) {
            app->input.down = 0;
            app->input.pressed = app->input.released = 0;
            app->input.dirty = 1;
        }
        return 0;
    case WM_KEYDOWN:
        if (wp == VK_ESCAPE) app->closed = 1;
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
    if (!on_thread(app) || !input || app->closed) return 0;
    if (wait && !app->input.dirty)
        MsgWaitForMultipleObjects(0, NULL, FALSE, INFINITE, QS_ALLINPUT);
    MSG msg;
    while (PeekMessageW(&msg, NULL, 0, 0, PM_REMOVE)) {
        TranslateMessage(&msg); DispatchMessageW(&msg);
    }
    *input = app->input;
    app->input.pressed = app->input.released = app->input.dirty = 0;
    app->input.wheel_delta = 0;
    return !app->closed;
}

int platform_window_handles(NativeWindow* app, WindowHandles* handles) {
    if (!on_thread(app) || !handles || !app->window) return 0;
    handles->instance = GetModuleHandleW(NULL);
    handles->window = app->window;
    return 1;
}

void platform_window_invalidate(NativeWindow* app) { if (on_thread(app)) app->input.dirty = 1; }
uint64_t platform_ticks(void) { return GetTickCount64(); }
uint32_t platform_thread_id(void) { return GetCurrentThreadId(); }
uint32_t platform_input_fact(uint32_t index) {
    switch (index) {
    case 0: return (uint32_t)sizeof(Input);
    case 1: return (uint32_t)offsetof(Input, wheel_delta);
    case 2: return (uint32_t)offsetof(Input, wheel_x);
    case 3: return (uint32_t)offsetof(Input, wheel_y);
    default: return UINT32_MAX;
    }
}
