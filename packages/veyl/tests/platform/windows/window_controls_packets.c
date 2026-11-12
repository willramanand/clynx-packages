// Execute the actual window adapter against fake Win32 objects only. No real
// windows, input, controls, settings, clipboard or desktop services are touched.
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>
#include <wchar.h>
#include "../../../src/platform/windows/native/window.h"
typedef struct {
    NativeWindow* app; RECT outer; DWORD style,exstyle; UINT dpi;
    WINDOWPLACEMENT placement; int visible,minimized,maximized,enabled,alive;
    wchar_t title[256];
} FakeWindow;
static FakeWindow windows[16]; static unsigned created,destroyed;
static HWND fake_active; static int fail_create,fail_adjust,fail_position,fail_monitor;
static HWND child_to_destroy; static unsigned enable_calls;
static UINT creation_dpi=96; static int suppress_size;
static LRESULT CALLBACK window_proc(HWND,UINT,WPARAM,LPARAM);
static FakeWindow* fake(HWND handle) { return (FakeWindow*)handle; }
static int border(DWORD style) { return style & WS_THICKFRAME ? 8 : 0; }
static int caption(DWORD style) { return (style & WS_CAPTION)==WS_CAPTION ? 30 : 0; }
static BOOL WINAPI adjust(LPRECT rect,DWORD style,BOOL menu,DWORD ex,UINT dpi) {
    (void)menu; (void)ex; if (fail_adjust) return FALSE;
    int b=border(style)*(int)dpi/96,c=caption(style)*(int)dpi/96; rect->left-=b; rect->top-=b+c; rect->right+=b; rect->bottom+=b; return TRUE;
}
static ATOM WINAPI register_class(const WNDCLASSW* ignored) { (void)ignored; return 1; }
static HCURSOR WINAPI load_cursor(HINSTANCE ignored,LPCSTR name) { (void)ignored; (void)name; return (HCURSOR)(uintptr_t)1; }
static HWND WINAPI create_window(DWORD ex,LPCWSTR cls,LPCWSTR title,DWORD style,int x,int y,int width,int height,HWND parent,HMENU menu,HINSTANCE instance,LPVOID data) {
    (void)cls; (void)parent; (void)menu; (void)instance;
    if (fail_create || created==16) return NULL;
    FakeWindow* win=&windows[created++]; win->app=data; win->style=style; win->exstyle=ex; win->dpi=creation_dpi; win->enabled=win->alive=1;
    win->outer=(RECT){x==CW_USEDEFAULT ? 100 : x,y==CW_USEDEFAULT ? 100 : y,0,0};
    win->outer.right=win->outer.left+width; win->outer.bottom=win->outer.top+height;
    win->placement=(WINDOWPLACEMENT){.length=sizeof(WINDOWPLACEMENT),.showCmd=SW_SHOWNORMAL,.rcNormalPosition=win->outer};
    wcscpy_s(win->title,256,title); return (HWND)win;
}
static LONG_PTR WINAPI get_long(HWND handle,int index) {
    if (index==GWLP_USERDATA) return (LONG_PTR)fake(handle)->app;
    return index==GWL_STYLE ? fake(handle)->style : fake(handle)->exstyle;
}
static LONG_PTR WINAPI set_long(HWND handle,int index,LONG_PTR value) {
    FakeWindow* win=fake(handle); LONG_PTR previous=get_long(handle,index);
    if (index==GWLP_USERDATA) win->app=(NativeWindow*)value;
    else if (index==GWL_STYLE) win->style=(DWORD)value; else win->exstyle=(DWORD)value; return previous;
}
static UINT WINAPI dpi_for(HWND handle) { return fake(handle)->dpi; }
static BOOL WINAPI client_rect(HWND handle,LPRECT output) {
    FakeWindow* win=fake(handle); int b=border(win->style)*(int)win->dpi/96;
    *output=(RECT){0,0,win->outer.right-win->outer.left-b*2,win->outer.bottom-win->outer.top-b*2-caption(win->style)*(int)win->dpi/96}; return TRUE;
}
static BOOL WINAPI client_screen(HWND handle,LPPOINT output) {
    FakeWindow* win=fake(handle); output->x+=win->outer.left+border(win->style)*(int)win->dpi/96; output->y+=win->outer.top+(border(win->style)+caption(win->style))*(int)win->dpi/96; return TRUE;
}
static BOOL WINAPI get_placement(HWND handle,WINDOWPLACEMENT* output) { *output=fake(handle)->placement; return TRUE; }
static BOOL WINAPI set_placement(HWND handle,const WINDOWPLACEMENT* value) { fake(handle)->placement=*value; fake(handle)->outer=value->rcNormalPosition; return TRUE; }
static BOOL WINAPI position(HWND handle,HWND after,int x,int y,int width,int height,UINT flags) {
    (void)after; if (fail_position) return FALSE; FakeWindow* win=fake(handle); int w=win->outer.right-win->outer.left,h=win->outer.bottom-win->outer.top;
    if (!(flags & SWP_NOMOVE)) { win->outer.left=x; win->outer.top=y; }
    if (!(flags & SWP_NOSIZE)) { w=width; h=height; }
    win->outer.right=win->outer.left+w; win->outer.bottom=win->outer.top+h;
    RECT client; client_rect(handle,&client); if (!suppress_size) window_proc(handle,WM_SIZE,0,MAKELPARAM(client.right,client.bottom)); return TRUE;
}
static BOOL WINAPI visible(HWND handle) { return fake(handle)->visible; }
static BOOL WINAPI iconic(HWND handle) { return fake(handle)->minimized; }
static BOOL WINAPI zoomed(HWND handle) { return fake(handle)->maximized; }
static HWND WINAPI active_window(void) { return fake_active; }
static BOOL WINAPI foreground(HWND handle) { fake_active=handle; return TRUE; }
static HWND WINAPI activate_window(HWND handle) { HWND previous=fake_active; fake_active=handle; return previous; }
static BOOL WINAPI enabled(HWND handle) { return fake(handle)->enabled; }
static BOOL WINAPI enable(HWND handle,BOOL value) { int previous=fake(handle)->enabled; fake(handle)->enabled=value; enable_calls++; return previous; }
static BOOL WINAPI show(HWND handle,int command) {
    FakeWindow* win=fake(handle); int previous=win->visible;
    win->visible=command!=SW_HIDE; win->minimized=command==SW_MINIMIZE; win->maximized=command==SW_MAXIMIZE;
    if (command!=SW_SHOWNOACTIVATE && command!=SW_HIDE) fake_active=handle;
    window_proc(handle,WM_SHOWWINDOW,win->visible,0); return previous;
}
static BOOL WINAPI destroy_window(HWND handle) {
    if (child_to_destroy) { HWND child=child_to_destroy; child_to_destroy=NULL; destroy_window(child); }
    FakeWindow* win=fake(handle); win->alive=0; destroyed++; window_proc(handle,WM_DESTROY,0,0); return TRUE;
}
static HMONITOR WINAPI from_window(HWND handle,DWORD flags) { (void)handle; (void)flags; return (HMONITOR)(uintptr_t)1; }
static BOOL WINAPI monitor_info(HMONITOR handle,LPMONITORINFO output) {
    (void)handle; if (fail_monitor) return FALSE;
    output->rcMonitor=(RECT){0,0,1920,1080}; output->rcWork=(RECT){0,0,1920,1040}; output->dwFlags=MONITORINFOF_PRIMARY;
    if (output->cbSize==sizeof(MONITORINFOEXW)) wcscpy_s(((MONITORINFOEXW*)output)->szDevice,CCHDEVICENAME,L"\\\\.\\DISPLAY1"); return TRUE;
}
static BOOL WINAPI enum_monitors(HDC dc,LPCRECT rect,MONITORENUMPROC callback,LPARAM data) { RECT bounds={0,0,1920,1080}; (void)dc; (void)rect; (void)callback((HMONITOR)(uintptr_t)1,NULL,&bounds,data); return TRUE; }
static int WINAPI title_get(HWND handle,LPWSTR output,int capacity) { wcscpy_s(output,(size_t)capacity,fake(handle)->title); return (int)wcslen(output); }
static BOOL WINAPI title_set(HWND handle,LPCWSTR title) { wcscpy_s(fake(handle)->title,256,title); return TRUE; }
#undef LoadCursor
#define LoadCursor load_cursor
#define RegisterClassW register_class
#define CreateWindowExW create_window
#define GetWindowLongPtrW get_long
#define SetWindowLongPtrW set_long
#define GetDpiForWindow dpi_for
#define AdjustWindowRectExForDpi adjust
#define GetClientRect client_rect
#define ClientToScreen client_screen
#define GetWindowPlacement get_placement
#define SetWindowPlacement set_placement
#define SetWindowPos position
#define IsWindowVisible visible
#define IsIconic iconic
#define IsZoomed zoomed
#define GetActiveWindow active_window
#define SetForegroundWindow foreground
#define SetActiveWindow activate_window
#define SetFocus activate_window
#define IsWindowEnabled enabled
#define EnableWindow enable
#define ShowWindow show
#define DestroyWindow destroy_window
#define MonitorFromWindow from_window
#define GetMonitorInfoW monitor_info
#define EnumDisplayMonitors enum_monitors
#define GetWindowTextW title_get
#define SetWindowTextW title_set
#include "../../../src/platform/windows/native/window.c"
static void require(int condition,int code) { if (!condition) { fprintf(stderr,"WINDOW CONTROLS FAILED: %d\n",code); exit(code); } }
static WindowOptions options(void) {
    WindowOptions value={0}; value.width=640; value.height=480; memcpy(value.title,"Controls",8); value.title_length=8;
    value.flags=WINDOW_POSITIONED|WINDOW_RESIZABLE|WINDOW_MINIMIZABLE|WINDOW_SHOW|WINDOW_FOCUS|WINDOW_TITLEBAR|WINDOW_CLOSE_REQUESTS;
    value.x=80; value.y=90; return value;
}
int main(void) {
    WindowOptions opts=options(); require(native_options_valid(&opts),1);
    require(option_style(&opts)==(WS_SYSMENU|WS_CAPTION|WS_THICKFRAME|WS_MAXIMIZEBOX|WS_MINIMIZEBOX),2);
    NativeWindow* a=platform_window_open_options(&opts); require(a && created==1,3);
    HWND handle=a->window; WindowState state={0};
    require(platform_window_state(a,&state)==1 && state.x==80 && state.y==90 && state.width==640 && state.height==480 && state.dpi==96 && (state.flags&WINDOW_VISIBLE),4);
    require(!strcmp(state.title,"Controls") && !strcmp(state.display,"\\\\.\\DISPLAY1"),5);
    require(platform_window_title(a,"Changed",7)==1 && platform_window_state(a,&state)==1 && !strcmp(state.title,"Changed"),6);
    require(platform_window_resize(a,700,500)==1 && platform_window_state(a,&state)==1 && state.width==700 && state.height==500,7);
    a->options.min_width=300; a->options.min_height=200; MINMAXINFO limits={0};
    window_proc(handle,WM_GETMINMAXINFO,0,(LPARAM)&limits); require(limits.ptMinTrackSize.x==316 && limits.ptMinTrackSize.y==246,8);
    fake(handle)->dpi=144; RECT suggested={50,60,900,700}; window_proc(handle,WM_DPICHANGED,MAKEWPARAM(144,144),(LPARAM)&suggested);
    require(a->dpi==144 && fake(handle)->outer.left==50 && platform_window_state(a,&state)==1 && state.dpi==144,9);
    RECT original=fake(handle)->outer; fake(handle)->placement.rcNormalPosition=original;
    require(platform_window_command(a,WINDOW_FULLSCREEN)==1 && a->fullscreen && platform_window_state(a,&state)==1 && (state.flags&WINDOW_IS_FULLSCREEN) && state.width==1920,10);
    require(platform_window_command(a,WINDOW_RESTORE)==1 && !a->fullscreen && !memcmp(&fake(handle)->outer,&original,sizeof(RECT)),11);
    require(platform_window_command(a,WINDOW_MINIMIZE)==1 && platform_window_state(a,&state)==1 && (state.flags&WINDOW_MINIMIZED) && !(state.flags&WINDOW_VISIBLE),12);
    require(platform_window_command(a,WINDOW_MAXIMIZE)==1 && platform_window_state(a,&state)==1 && (state.flags&WINDOW_MAXIMIZED),13);
    require(platform_window_command(a,WINDOW_HIDE)==1 && platform_window_state(a,&state)==1 && !(state.flags&WINDOW_VISIBLE),14);
    window_proc(handle,WM_CLOSE,0,0); uint64_t first=a->pending_close;
    require(first && !a->closed && a->input.dirty && platform_window_state(a,&state)==1 && state.close_sequence==first,15);
    window_proc(handle,WM_CLOSE,0,0); require(a->pending_close==first,16);
    require(!platform_window_close_decision(a,a->identity+1,first,1) && !platform_window_close_decision(a,a->identity,first+1,1),17);
    require(platform_window_close_decision(a,a->identity,first,0)==1 && !a->pending_close && !a->closed,18);
    window_proc(handle,WM_CLOSE,0,0); require(a->pending_close>first && !platform_window_close_decision(a,a->identity,first,1),19);
    platform_window_close_decision(a,a->identity,a->pending_close,0);
    platform_window_command(a,WINDOW_ACTIVATE); fake(handle)->enabled=1;
    WindowOptions modal=options(); modal.kind=WINDOW_DIALOG; modal.flags&=~(uint32_t)WINDOW_SHOW;
    suppress_size=1; creation_dpi=144;
    NativeWindow* dialog=platform_window_open_options(&modal); require(dialog && dialog->parent_identity==a->identity && !fake(handle)->enabled && !fake(dialog->window)->visible && dialog->input.width==640 && dialog->input.height==480,20);
    require(platform_window_state(dialog,&state)==1 && state.x==80 && state.y==90 && state.width==640 && state.dpi==144,39);
    suppress_size=0; creation_dpi=96;
    platform_window_close(dialog); require(fake(handle)->enabled,21);
    fake(handle)->enabled=0; dialog=platform_window_open_options(&modal); require(dialog && !dialog->parent_was_enabled,22);
    platform_window_close(dialog); require(!fake(handle)->enabled,23); fake(handle)->enabled=1;
    fail_create=1; require(!platform_window_open_options(&modal) && fake(handle)->enabled,24); fail_create=0;
    FakeWindow foreign={0}; foreign.enabled=1; foreign.app=(NativeWindow*)(uintptr_t)1; fake_active=(HWND)&foreign;
    dialog=platform_window_open_options(&modal); require(dialog && !dialog->parent_window && foreign.enabled,25); platform_window_close(dialog);
    WindowOptions popup=options(); popup.kind=WINDOW_POPUP; popup.flags=WINDOW_SHOW; popup.display_length=12; memcpy(popup.display,"\\\\.\\DISPLAY1",12);
    NativeWindow* pop=platform_window_open_options(&popup); require(pop && fake(pop->window)->exstyle==(WS_EX_TOOLWINDOW|WS_EX_TOPMOST) && fake(pop->window)->style==WS_POPUP,26); platform_window_close(pop);
    WindowState sentinel={0}; sentinel.width=777; DWORD thread=a->thread; a->thread=0;
    require(!platform_window_state(a,&sentinel) && sentinel.width==777 && !platform_window_command(a,WINDOW_HIDE),27); a->thread=thread;
    opts.width=0; unsigned count=created; require(!platform_window_open_options(&opts) && created==count,28);
    fail_monitor=1; require(platform_window_state(a,&sentinel)==-1 && sentinel.width==777,33); fail_monitor=0;
    // A retired parent's identity cannot re-enable a different registered owner,
    // even if the OS has reused its handle value before child cleanup.
    fake_active=handle; dialog=platform_window_open_options(&modal); require(dialog && !fake(handle)->enabled,34);
    window_proc(handle,WM_CLOSE,0,0); require(platform_window_close_decision(a,a->identity,a->pending_close,1)==1 && a->closed,29);
    require(!platform_window_state(a,&sentinel) && sentinel.width==777,30); platform_window_close(a);
    WindowOptions replacement_options=options(); NativeWindow* replacement=platform_window_open_options(&replacement_options); require(replacement!=NULL,35);
    fake(replacement->window)->enabled=0; dialog->parent_window=replacement->window;
    platform_window_close(dialog); require(!fake(replacement->window)->enabled,36);
    fake_active=replacement->window; fake(fake_active)->enabled=1;
    dialog=platform_window_open_options(&modal); require(dialog && !fake(fake_active)->enabled,37);
    child_to_destroy=dialog->window; unsigned before_cleanup=enable_calls;
    platform_window_close(replacement);
    require(dialog->closed && !dialog->window && enable_calls==before_cleanup,38); platform_window_close(dialog);
    require(destroyed==created && !owned_windows,31);
    require(platform_window_control_fact(0)==sizeof(WindowOptions) && platform_window_control_fact(1)==sizeof(WindowState) && platform_window_control_fact(9)==64,32);
    puts("Windows controls V199 fake-adapter checks passed: options/styles, copied geometry/DPI/title, controls/fullscreen restore, modal lifetime, close tokens and guarded atomic state; no real windows"); return 0;
}
