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

// Source WindowsSystemSettings: zero initial values, chars then lines, failed
// independent reads retain prior values, only GET notifications refresh both.
typedef struct {uint32_t chars,lines;} InputWheelSettings;
typedef BOOL (WINAPI *InputWheelSpi)(UINT,UINT,PVOID,UINT);
static inline void input_wheel_settings_update(InputWheelSettings* settings,InputWheelSpi query,UINT action){
 if(!settings||!query||(action&&action!=SPI_GETWHEELSCROLLCHARS&&action!=SPI_GETWHEELSCROLLLINES))return;
 UINT value=0;if(query(SPI_GETWHEELSCROLLCHARS,0,&value,0))settings->chars=value;
 value=0;if(query(SPI_GETWHEELSCROLLLINES,0,&value,0))settings->lines=value;
}
// Preserve the original kind/raw detents while carrying source Lines metadata.
static inline int input_wheel_event_scaled(const InputWheelSettings* settings,InputWheelToClient convert,HWND window,
 UINT message,WPARAM wp,LPARAM lp,uint32_t modifiers,InputEvent* output){
 if(!settings||!output)return 0;InputEvent event;
 if(!input_wheel_event(convert,window,message,wp,lp,modifiers,&event))return 0;
 event.scroll.enabled=1;event.scroll.unit=INPUT_SCROLL_LINES;event.scroll.touch_phase=INPUT_TOUCH_MOVED;event.scroll.source=INPUT_SCROLL_POINTER;
 if(message==WM_MOUSEHWHEEL)event.scroll.x=-event.delta*(float)settings->chars;
 else if(modifiers&INPUT_SHIFT)event.scroll.x=event.delta*(float)settings->chars;
 else event.scroll.y=event.delta*(float)settings->lines;
 *output=event;return 1;
}