#pragma once
#include <windows.h>
#include <windowsx.h>
#include "window.h"
typedef BOOL (WINAPI *InputWheelToClient)(HWND, LPPOINT);
// Shared by the actual window procedure and headless fake-API checks.
static int input_wheel_event(InputWheelToClient convert, HWND window, UINT message,
    WPARAM wp, LPARAM lp, uint32_t modifiers, InputEvent* output) {
    if (!convert || !output || (message != WM_MOUSEWHEEL && message != WM_MOUSEHWHEEL) ||
        (modifiers & ~(uint32_t)(INPUT_SHIFT | INPUT_CONTROL | INPUT_ALT | INPUT_SUPER | INPUT_FUNCTION))) return 0;
    POINT point = {GET_X_LPARAM(lp), GET_Y_LPARAM(lp)};
    if (!convert(window, &point)) return 0;
    InputEvent event = {0};
    event.kind = message == WM_MOUSEHWHEEL ? INPUT_WHEEL_HORIZONTAL : INPUT_WHEEL;
    event.x = (float)point.x; event.y = (float)point.y;
    event.delta = (float)GET_WHEEL_DELTA_WPARAM(wp) / WHEEL_DELTA;
    event.modifiers = modifiers;
    *output = event;
    return 1;
}
