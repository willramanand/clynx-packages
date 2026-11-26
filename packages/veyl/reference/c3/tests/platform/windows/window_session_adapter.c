// Actual native procedure/poll with fake HWNDs and messages only. No OS shutdown,
// logoff, real windows, input or process termination is requested.
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
static unsigned session_posts,session_peeks,session_dispatches;
static void WINAPI session_post_quit(int code){if(code)ExitProcess(201);session_posts++;}
static BOOL WINAPI session_peek(LPMSG,HWND,UINT,UINT,UINT);
static LRESULT WINAPI session_dispatch(const MSG*);
#define PostQuitMessage session_post_quit
#define PeekMessageW session_peek
#define DispatchMessageW session_dispatch
#define main legacy_controls_main
#include "window_controls_packets.c"
#undef main
static NativeWindow* session_target;
static unsigned session_script;
static LRESULT WINAPI session_dispatch(const MSG* message){session_dispatches++;return window_proc(message->hwnd,message->message,message->wParam,message->lParam);}
static BOOL WINAPI session_peek(LPMSG output,HWND window,UINT first,UINT last,UINT remove){
    (void)first;(void)last;session_peeks++;
    if(!session_script)return FALSE;
    if(session_script==1 && !window && remove==PM_NOREMOVE){
        session_script=0;window_proc(session_target->window,WM_ENDSESSION,TRUE,ENDSESSION_LOGOFF);return FALSE;
    }
    if(session_script==2 && window==session_target->window && remove==PM_REMOVE){
        session_script=0;window_proc(window,WM_ENDSESSION,TRUE,0);return FALSE;
    }
    if((session_script==3 && !window && remove==PM_NOREMOVE)||(session_script==4 && window==session_target->window && remove==PM_REMOVE)){
        session_script=0;window_proc(session_target->window,WM_ENDSESSION,TRUE,0);
        *output=(MSG){.hwnd=session_target->window,.message=WM_KEYDOWN,.wParam=VK_F5,.lParam=1};return TRUE;
    }
    return FALSE;
}
int main(void){
    require(legacy_controls_main()==0,202);created=destroyed=0;fake_active=NULL;memset(windows,0,sizeof(windows));
    WindowOptions opts=options();NativeWindow* a=platform_window_open_options(&opts);NativeWindow* b=platform_window_open_options(&opts);require(a&&b,203);
    Input* packet=calloc(1,sizeof(*packet));require(packet!=NULL,204);packet->width=777;
    uint32_t count=a->input.count;uint64_t close=a->pending_close;
    require(window_proc(a->window,WM_QUERYENDSESSION,0,ENDSESSION_LOGOFF)==TRUE&&!thread_quit_requested&&!session_posts,205);
    require(window_proc(b->window,WM_QUERYENDSESSION,0,0)==TRUE&&!thread_quit_requested&&!session_posts,206);
    require(!window_proc(a->window,WM_ENDSESSION,FALSE,ENDSESSION_LOGOFF)&&!thread_quit_requested&&!session_posts&&a->input.count==count&&a->pending_close==close,207);
    // A sent message can arrive during PeekMessage even when no queued message
    // is returned. Exit this poll without publishing an unrelated input packet.
    session_target=a;session_script=1;
    require(!platform_window_poll_timeout(a,0,0,packet)&&thread_quit_requested&&session_posts==1&&packet->width==777,208);
    unsigned peeks=session_peeks;
    require(!window_proc(b->window,WM_ENDSESSION,TRUE,0)&&!window_proc(a->window,WM_ENDSESSION,TRUE,ENDSESSION_LOGOFF)&&session_posts==1,209);
    b->pending_key=1;b->input_error=1;b->input.overflow=1;
    require(!platform_window_poll_timeout(b,0,0,packet)&&packet->width==777&&session_peeks==peeks,210);
    b->pending_key=0;b->input_error=0;b->input.overflow=0;
    // Also cover a sent session message during the HWND-specific queue scan.
    thread_quit_requested=0;session_script=2;
    require(!platform_window_poll_timeout(a,0,0,packet)&&thread_quit_requested&&session_posts==2&&packet->width==777,211);
    // A sent shutdown can also accompany a successfully returned queued key.
    // Neither a key ticket nor native dispatch is admitted after termination.
    thread_quit_requested=0;session_script=3;
    require(!platform_window_poll_timeout(a,0,0,packet)&&thread_quit_requested&&session_posts==3&&!a->pending_key&&!session_dispatches,214);
    thread_quit_requested=0;session_script=4;
    require(!platform_window_poll_timeout(a,0,0,packet)&&thread_quit_requested&&session_posts==4&&!a->pending_key&&!session_dispatches&&packet->width==777,215);
    require(!window_proc(b->window,WM_ENDSESSION,FALSE,0)&&thread_quit_requested&&session_posts==4,216);
    // Native ownership stays with the checked host; shutdown does not directly
    // destroy windows or deliver arbitrary application callbacks during dispatch.
    require(!a->closed&&!b->closed&&created==2&&!destroyed&&!a->pending_close&&!b->pending_close,212);
    platform_window_close(a);platform_window_close(b);free(packet);
    require(created==destroyed&&!owned_windows,213);
    puts("Session actual fake-adapter passed: query acceptance, cancellation, shared exactly-once quit, sent-message scan races, pending-key/error precedence and ordinary owner cleanup; no OS shutdown");return 0;
}
