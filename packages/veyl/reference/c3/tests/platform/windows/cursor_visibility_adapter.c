// Actual native window procedure, fake owned windows and SetCursor only.
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <stdint.h>
static unsigned cursor_sets,tracks;static HCURSOR last_cursor;static DWORD last_track_flags;
static HCURSOR WINAPI cursor_set(HCURSOR value){HCURSOR previous=last_cursor;last_cursor=value;cursor_sets++;return previous;}
static BOOL WINAPI track_mouse(LPTRACKMOUSEEVENT value){tracks++;last_track_flags=value->dwFlags;return TRUE;}
#define SetCursor cursor_set
#define TrackMouseEvent track_mouse
#define main legacy_controls_main
#include "window_controls_packets.c"
#undef main
int main(void){
 require(legacy_controls_main()==0,60);created=destroyed=0;fake_active=NULL;memset(windows,0,sizeof(windows));cursor_sets=tracks=0;window_cursor_visible=1;
 WindowOptions opts=options();NativeWindow* a=platform_window_open_options(&opts);NativeWindow* b=platform_window_open_options(&opts);require(a&&b,61);uint32_t visible;
 require(platform_cursor_visible(&visible)==1&&visible==1&&platform_cursor_fact(0)==1&&platform_cursor_fact(1)==4&&platform_cursor_fact(2)==20,62);
 require(platform_cursor_hide_until_mouse_moves()==1&&platform_cursor_visible(&visible)==1&&!visible&&!cursor_sets,63);
 window_proc(a->window,WM_MOUSEMOVE,0,MAKELPARAM(35,30));require(visible==0&&window_cursor_visible&&cursor_sets==1&&last_cursor==a->cursor_handle&&a->cursor_hovered&&a->pointer.inside,64);
 require(platform_cursor_hide_until_mouse_moves()==1&&!window_cursor_visible&&cursor_sets==2&&!last_cursor,65);
 require(platform_cursor_hide_until_mouse_moves()==1&&cursor_sets==2,66);
 require(platform_window_set_cursor(a,1)==1&&a->cursor_style==1&&!window_cursor_visible&&!last_cursor,67);
 unsigned count=a->input.count,before=cursor_sets;window_proc(a->window,WM_MOUSEMOVE,0,MAKELPARAM(35,30));require(window_cursor_visible&&cursor_sets==before+1&&a->input.count==count&&last_cursor==a->cursor_handle,68);
 platform_cursor_hide_until_mouse_moves();before=cursor_sets;window_proc(a->window,WM_MOUSELEAVE,0,0);require(window_cursor_visible&&!a->cursor_hovered&&!a->pointer.inside&&cursor_sets==before,69);
 a->input.count=0;window_proc(a->window,WM_MOUSEMOVE,0,MAKELPARAM(35,30));require(a->input.count==1&&a->input.events[0].kind==INPUT_MOVE,70);
 a->input.count=0;window_proc(a->window,WM_MOUSEMOVE,0,MAKELPARAM(35,30));require(!a->input.count,71);
 window_proc(a->window,WM_MOUSELEAVE,0,0);platform_cursor_hide_until_mouse_moves();before=cursor_sets;window_proc(b->window,WM_NCMOUSEMOVE,0,MAKELPARAM(40,20));require(window_cursor_visible&&cursor_sets==before+1&&b->cursor_hovered&&!b->pointer.inside&&(last_track_flags&TME_NONCLIENT),72);
 platform_cursor_hide_until_mouse_moves();before=cursor_sets;window_proc(b->window,WM_SETCURSOR,0,MAKELPARAM(HTLEFT,WM_MOUSEMOVE));require(cursor_sets==before&&!window_cursor_visible,73);
 window_proc(b->window,WM_NCMOUSELEAVE,0,0);require(window_cursor_visible&&!b->cursor_hovered,74);
 a->pointer.inside=a->cursor_hovered=0;platform_cursor_hide_until_mouse_moves();before=cursor_sets;platform_window_close(a);platform_window_close(b);require(!owned_windows&&created==destroyed&&cursor_sets==before,75);
 require(platform_cursor_visible(&visible)==1&&!visible&&platform_cursor_hide_until_mouse_moves()==1&&cursor_sets==before,76);
 puts("Cursor actual fake-adapter passed: shared UI-thread flag, owned/client+NC hover, idempotent hide/no-window state, style while hidden, restore before duplicate suppression, same-position re-entry, NC resize guards and no late window retains; no real cursor/input");return 0;
}
