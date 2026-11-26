// Pinned GPUI Windows events.rs mouse transport and window.rs ClickState.
// Zed Industries, Apache-2.0. Original bounded copied-packet adaptation.
#pragma once
typedef struct {
    uint32_t button; uint64_t count,last_time;
    int32_t x,y,width,height; uint32_t interval;
    int tracking,inside; uint32_t held;
} InputPointer;
static void input_pointer_settings(InputPointer* state,WPARAM item) {
    if (!item || item==29) state->width=GetSystemMetrics(SM_CXDOUBLECLK);
    if (!item || item==30) state->height=GetSystemMetrics(SM_CYDOUBLECLK);
    if (!item || item==32) state->interval=GetDoubleClickTime();
}
static uint32_t input_pointer_pressed(WPARAM flags) {
    return flags & MK_LBUTTON ? INPUT_BUTTON_LEFT : flags & MK_RBUTTON ? INPUT_BUTTON_RIGHT :
        flags & MK_MBUTTON ? INPUT_BUTTON_MIDDLE : flags & MK_XBUTTON1 ? INPUT_BUTTON_BACK :
        flags & MK_XBUTTON2 ? INPUT_BUTTON_FORWARD : INPUT_BUTTON_NONE;
}
static int input_pointer_click(InputPointer* state,uint32_t button,int32_t x,int32_t y,uint64_t now,uint64_t* count) {
    int64_t dx=(int64_t)x-state->x,dy=(int64_t)y-state->y;
    if (dx<0) dx=-dx; if (dy<0) dy=-dy;
    // Source uses the FULL system tolerances, inclusive spatial edges, and a
    // strict time comparison. It does not limit the count to a double click.
    int consecutive=state->button==button && now>=state->last_time && now-state->last_time<state->interval &&
        dx<=state->width && dy<=state->height;
    if (consecutive && state->count==UINT64_MAX) return 0;
    state->count=consecutive ? state->count+1 : 1;
    state->button=button; state->x=x; state->y=y; state->last_time=now; *count=state->count; return 1;
}
static int input_pointer_coalesces(const InputEvent* previous,const InputEvent* next) {
    if (previous->kind!=next->kind) return 0;
    if (next->kind==INPUT_RESIZE) return 1;
    return next->kind==INPUT_MOVE && previous->pressed_button==next->pressed_button && previous->modifiers==next->modifiers;
}
