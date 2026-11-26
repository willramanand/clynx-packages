// Run the actual adapter with fake Win32 pointer/cursor APIs. No desktop input,
// windows, cursor/settings changes, clipboard or shell operations occur.
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <stdint.h>
#include <stdlib.h>
#include <stdio.h>
#include "../../../src/platform/windows/native/window.h"
static LRESULT CALLBACK window_proc(HWND,UINT,WPARAM,LPARAM);
static HWND pointer_capture;
static uint64_t pointer_time=1000;
static int pointer_width=4,pointer_height=6,pointer_interval=500,pointer_shift;
static unsigned pointer_tracks,pointer_sets,pointer_defaults;
static int pointer_track_fail;
static HCURSOR pointer_cursor;
static BOOL WINAPI pointer_track(LPTRACKMOUSEEVENT value) {
    if (value->cbSize!=sizeof(*value) || value->dwFlags!=TME_LEAVE || !value->hwndTrack) abort();
    pointer_tracks++; return !pointer_track_fail;
}
static HWND WINAPI pointer_set_capture(HWND handle) {
    HWND old=pointer_capture; pointer_capture=handle;
    if (old && old!=handle) window_proc(old,WM_CAPTURECHANGED,0,(LPARAM)handle); return old;
}
static BOOL WINAPI pointer_release(void) {
    HWND old=pointer_capture; pointer_capture=NULL;
    if (old) window_proc(old,WM_CAPTURECHANGED,0,0); return TRUE;
}
static HWND WINAPI pointer_get_capture(void) { return pointer_capture; }
static ULONGLONG WINAPI pointer_ticks(void) { return pointer_time; }
static UINT WINAPI pointer_double_time(void) { return (UINT)pointer_interval; }
static int WINAPI pointer_metrics(int metric) {
    if (metric==SM_CXDOUBLECLK) return pointer_width;
    if (metric==SM_CYDOUBLECLK) return pointer_height; abort();
}
static SHORT WINAPI pointer_key(int key) { return key==VK_SHIFT && pointer_shift ? (SHORT)-32768 : 0; }
static HANDLE WINAPI pointer_load(HINSTANCE instance,LPCWSTR name,UINT type,int width,int height,UINT flags) {
    if (instance || type!=IMAGE_CURSOR || width || height || flags!=(LR_DEFAULTSIZE|LR_SHARED)) abort();
    return (HANDLE)(uintptr_t)name;
}
static HCURSOR WINAPI pointer_set(HCURSOR cursor) { HCURSOR old=pointer_cursor; pointer_cursor=cursor; pointer_sets++; return old; }
static LRESULT WINAPI pointer_default(HWND window,UINT message,WPARAM wp,LPARAM lp) {
    (void)window;(void)message;(void)wp;(void)lp; pointer_defaults++; return 77;
}
#define TrackMouseEvent pointer_track
#define SetCapture pointer_set_capture
#define ReleaseCapture pointer_release
#define GetCapture pointer_get_capture
#define GetTickCount64 pointer_ticks
#define GetDoubleClickTime pointer_double_time
#define GetSystemMetrics pointer_metrics
#define GetKeyState pointer_key
#define LoadImageW pointer_load
#define SetCursor pointer_set
#define DefWindowProcW pointer_default
#define main controls_base_main
#include "window_controls_packets.c"
#undef main
static void clear_pointer_input(NativeWindow* a) { a->input.count=a->input.overflow=a->input.dirty=0; }
int main(void) {
    InputPointer clicks={0}; input_pointer_settings(&clicks,0); uint64_t count=0;
    require(input_pointer_click(&clicks,1,10,10,1000,&count) && count==1,101);
    require(input_pointer_click(&clicks,1,14,16,1499,&count) && count==2,102);
    require(input_pointer_click(&clicks,1,10,10,1998,&count) && count==3,103);
    require(input_pointer_click(&clicks,1,10,10,2498,&count) && count==1,104);
    require(input_pointer_click(&clicks,2,10,10,2499,&count) && count==1,105);
    require(input_pointer_click(&clicks,2,15,10,2500,&count) && count==1,106);
    require(input_pointer_click(&clicks,2,15,17,2501,&count) && count==1,107);
    clicks.count=UINT64_MAX; InputPointer before=clicks;
    require(!input_pointer_click(&clicks,2,15,17,2502,&count) && !memcmp(&clicks,&before,sizeof(clicks)),108);
    pointer_width=8; input_pointer_settings(&clicks,29); require(clicks.width==8 && clicks.height==6 && clicks.interval==500,109); pointer_width=4;
    require(input_pointer_pressed(MK_LBUTTON|MK_RBUTTON)==1 && input_pointer_pressed(MK_RBUTTON|MK_MBUTTON)==2 &&
        input_pointer_pressed(MK_MBUTTON|MK_XBUTTON1)==3 && input_pointer_pressed(MK_XBUTTON1|MK_XBUTTON2)==4 && input_pointer_pressed(MK_XBUTTON2)==5,110);
    WindowOptions opts=options(); NativeWindow* a=platform_window_open_options(&opts); require(a!=NULL,111); HWND handle=a->window;
    const UINT downs[]={WM_LBUTTONDOWN,WM_RBUTTONDOWN,WM_MBUTTONDOWN,WM_XBUTTONDOWN,WM_XBUTTONDOWN};
    const UINT ups[]={WM_LBUTTONUP,WM_RBUTTONUP,WM_MBUTTONUP,WM_XBUTTONUP,WM_XBUTTONUP};
    for (unsigned i=0;i<5;i++) {
        clear_pointer_input(a); pointer_time+=1000;
        WPARAM wp=i<3 ? 0 : MAKEWPARAM(0,i==3 ? XBUTTON1 : XBUTTON2);
        window_proc(handle,downs[i],wp,MAKELPARAM(-9,12));
        require(a->input.count==1 && a->input.events[0].button==i+1 && a->input.events[0].click_count==1 &&
            a->input.events[0].x==-9 && a->input.down==(unsigned)(i==0) && pointer_capture==handle,112);
        window_proc(handle,ups[i],wp,MAKELPARAM(10,13));
        require(a->input.count==2 && a->input.events[1].kind==INPUT_RELEASE && a->input.events[1].button==i+1 &&
            a->input.events[1].click_count==1 && !a->input.down && !pointer_capture,113);
    }
    clear_pointer_input(a); pointer_track_fail=1;
    window_proc(handle,WM_MOUSEMOVE,0,MAKELPARAM(10,20));
    require(pointer_tracks==1 && !a->pointer.tracking && a->pointer.inside,114);
    pointer_track_fail=0; window_proc(handle,WM_MOUSEMOVE,0,MAKELPARAM(11,20));
    require(pointer_tracks==2 && a->pointer.tracking && a->input.count==1,115);
    window_proc(handle,WM_MOUSEMOVE,0,MAKELPARAM(11,20)); require(a->input.count==1,116);
    clear_pointer_input(a);
    for (int i=0;i<400;i++) window_proc(handle,WM_MOUSEMOVE,MK_LBUTTON,MAKELPARAM(i+1,20));
    require(a->input.count==1 && !a->input.overflow && a->input.events[0].x==400 && a->input.events[0].pressed_button==1,117);
    window_proc(handle,WM_MOUSEMOVE,MK_RBUTTON,MAKELPARAM(401,20));
    pointer_shift=1; window_proc(handle,WM_MOUSEMOVE,MK_RBUTTON,MAKELPARAM(402,20)); pointer_shift=0;
    require(a->input.count==3 && a->input.events[1].pressed_button==2 && a->input.events[2].modifiers==INPUT_SHIFT,118);
    window_proc(handle,WM_RBUTTONDOWN,0,MAKELPARAM(402,20));
    window_proc(handle,WM_MOUSEMOVE,MK_RBUTTON,MAKELPARAM(403,20));
    window_proc(handle,WM_RBUTTONUP,0,MAKELPARAM(403,20));
    require(a->input.count==6 && a->input.events[3].kind==INPUT_PRESS && a->input.events[4].kind==INPUT_MOVE && a->input.events[5].kind==INPUT_RELEASE,119);
    clear_pointer_input(a);
    for (int i=0;i<400;i++) window_proc(handle,WM_SIZE,0,MAKELPARAM(100+i,60));
    require(a->input.count==1 && a->input.events[0].width==499 && a->input.width==499 && !a->input.overflow,120);
    simple_event(a,INPUT_TEXT_BOUNDARY); window_proc(handle,WM_SIZE,0,MAKELPARAM(300,60)); require(a->input.count==3,121);
    clear_pointer_input(a); InputEvent event={0};
    for (unsigned i=0;i<INPUT_CAPACITY;i++) { event.kind=i%2 ? INPUT_MOVE : INPUT_RESIZE; enqueue(a,event); }
    event.kind=INPUT_MOVE; event.x=300; enqueue(a,event); require(a->input.count==INPUT_CAPACITY && !a->input.overflow,122);
    event.kind=INPUT_RESIZE; enqueue(a,event); require(a->input.overflow,123);
    clear_pointer_input(a); a->pointer.inside=1;
    const UINT aliases[]={32512,32513,32515,32512,32512,32649,32644,32644,32644,32645,32645,32645,32642,32643,32644,32645,32513,32648,32649,32512,32512};
    for (uint32_t i=0;i<21;i++) {
        uint32_t reported=99; require(platform_window_set_cursor(a,i)==1 && platform_window_cursor(a,&reported)==1 && reported==i && (uintptr_t)pointer_cursor==aliases[i],124);
    }
    unsigned calls=pointer_sets; require(platform_window_set_cursor(a,21)==-1 && pointer_sets==calls && a->cursor_style==20,125);
    require(window_proc(handle,WM_SETCURSOR,(WPARAM)handle,MAKELPARAM(HTCLIENT,0))==TRUE && pointer_sets==calls+1,126);
    calls=pointer_sets; unsigned defaults=pointer_defaults;
    require(window_proc(handle,WM_SETCURSOR,(WPARAM)handle,MAKELPARAM(HTTOPLEFT,0))==77 && pointer_sets==calls && pointer_defaults==defaults+1,127);
    fake(handle)->enabled=0;
    require(window_proc(handle,WM_SETCURSOR,(WPARAM)handle,MAKELPARAM(HTCLIENT,0))==77 && pointer_sets==calls,128); fake(handle)->enabled=1;
    window_proc(handle,WM_MOUSELEAVE,0,0);
    require(a->input.count==1 && a->input.events[0].kind==INPUT_LEAVE && !a->pointer.tracking && !a->pointer.inside,129);
    calls=pointer_sets; require(platform_window_set_cursor(a,5)==1 && pointer_sets==calls,130);
    clear_pointer_input(a); pointer_time+=1000; window_proc(handle,WM_LBUTTONDOWN,0,MAKELPARAM(10,20));
    window_proc(handle,WM_CAPTURECHANGED,0,0);
    require(a->input.count==2 && a->input.events[1].kind==INPUT_CANCEL && !a->input.down && !a->pointer.held,131); pointer_capture=NULL;
    uint32_t sentinel=99; DWORD thread=a->thread; a->thread=0;
    require(!platform_window_cursor(a,&sentinel) && sentinel==99 && !platform_window_set_cursor(a,0),132); a->thread=thread;
    a->closed=1; require(!platform_window_cursor(a,&sentinel) && sentinel==99 && !platform_window_set_cursor(a,0),133);
    platform_window_close(a);
    puts("Pointer/cursor V203 fake-adapter checks passed: buttons/counts/pressed priority/leave, source stock aliases, lifetime guards, adjacent coalescing/barriers/capacity; no real windows/input/cursor mutation");
    return 0;
}
