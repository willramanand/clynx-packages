// Exercise the actual Win32 message pump: both edges can arrive in one poll.
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <stdio.h>
#include "../native/window.h"

int main(void) {
    NativeWindow* window = platform_window_open("Input check", 64, 64);
    if (!window) return 1;
    WindowHandles handles;
    if (!platform_window_handles(window, &handles)) return 2;
    HWND hwnd = (HWND)handles.window;
    ShowWindow(hwnd, SW_HIDE);
    Input input;
    if (!platform_window_poll(window, 0, &input)) return 3;
    if (!PostMessageW(hwnd, WM_LBUTTONDOWN, MK_LBUTTON, MAKELPARAM(10, 11)) ||
        !PostMessageW(hwnd, WM_LBUTTONUP, 0, MAKELPARAM(12, 13))) return 4;
    if (!platform_window_poll(window, 0, &input)) return 5;
    if (!input.pressed || !input.released || input.down || input.mouse_x != 12 || input.mouse_y != 13) {
        fputs("INPUT CHECK FAILED: a completed click must retain both edges in one poll\n", stderr);
        platform_window_close(window);
        return 6;
    }
    if (!platform_window_poll(window, 0, &input) || input.pressed || input.released) return 7;
    if (!PostMessageW(hwnd, WM_LBUTTONDOWN, MK_LBUTTON, MAKELPARAM(10, 11))) return 8;
    if (!platform_window_poll(window, 0, &input) || !input.down || !input.pressed) return 9;
    ReleaseCapture();
    if (!platform_window_poll(window, 0, &input) || input.down || input.pressed || input.released) return 10;
    POINT point = {12, 13};
    if (!ClientToScreen(hwnd, &point)) return 11;
    if (!PostMessageW(hwnd, WM_MOUSEWHEEL, MAKEWPARAM(0, 30), MAKELPARAM(point.x, point.y)) ||
        !PostMessageW(hwnd, WM_MOUSEWHEEL, MAKEWPARAM(0, 60), MAKELPARAM(point.x, point.y))) return 12;
    if (!platform_window_poll(window, 0, &input) || input.wheel_delta != 0.75f ||
        input.wheel_x != 12 || input.wheel_y != 13 || !input.dirty) return 13;
    if (!platform_window_poll(window, 0, &input) || input.wheel_delta != 0) return 14;
    if (!PostMessageW(hwnd, WM_MOUSEWHEEL, MAKEWPARAM(0, (WORD)-60), MAKELPARAM(point.x, point.y))) return 15;
    if (!platform_window_poll(window, 0, &input) || input.wheel_delta != -0.5f) return 16;
    platform_window_close(window);
    puts("Native input check passed: click edges, capture cancellation, fractional/signed wheel coordinates and poll reset");
    return 0;
}
