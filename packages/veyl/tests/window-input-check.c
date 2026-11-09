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
    platform_window_close(window);
    puts("Native input check passed: coalesced click edges and capture cancellation");
    return 0;
}
