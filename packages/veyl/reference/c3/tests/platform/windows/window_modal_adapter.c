// Actual adapter with an entirely fake HWND/message/timer surface. No real
// windows, OS timers, injected input, modal drag or desktop settings are used.
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <stdint.h>
static UINT_PTR WINAPI modal_set_timer(HWND,UINT_PTR,UINT,TIMERPROC);
static BOOL WINAPI modal_kill_timer(HWND,UINT_PTR);
static BOOL WINAPI modal_post(HWND,UINT,WPARAM,LPARAM);
static BOOL WINAPI modal_peek(LPMSG,HWND,UINT,UINT,UINT);
static BOOL WINAPI modal_translate(const MSG*);
static LRESULT WINAPI modal_dispatch(const MSG*);
#define SetTimer modal_set_timer
#define KillTimer modal_kill_timer
#define PostMessageW modal_post
#define PeekMessageW modal_peek
#define TranslateMessage modal_translate
#define DispatchMessageW modal_dispatch
#define main window_controls_legacy_main
#include "window_controls_packets.c"
#undef main
static unsigned timers_started,timers_stopped,cancel_posts,callbacks,translated,script,fail_callback,fail_timer;
static NativeWindow* subject;
static UINT_PTR WINAPI modal_set_timer(HWND window,UINT_PTR id,UINT interval,TIMERPROC callback){
 require(window==subject->window&&id==WINDOW_MODAL_TIMER&&interval==16&&!callback,101);
 timers_started++;return fail_timer?0:id;
}
static BOOL WINAPI modal_kill_timer(HWND window,UINT_PTR id){require(window!=NULL&&id==WINDOW_MODAL_TIMER,102);timers_stopped++;return TRUE;}
static BOOL WINAPI modal_post(HWND window,UINT kind,WPARAM wp,LPARAM lp){require(window!=NULL&&kind==WM_CANCELMODE&&!wp&&!lp,103);cancel_posts++;return TRUE;}
static BOOL WINAPI modal_peek(LPMSG output,HWND window,UINT first,UINT last,UINT remove){
 if(!window&&remove==PM_NOREMOVE)return FALSE;
 (void)first;(void)last;require(window==subject->window&&remove==PM_REMOVE,104);
 if(!script)return FALSE;*output=(MSG){.hwnd=window,.message=WM_APP+123};script=0;return TRUE;
}
static BOOL WINAPI modal_translate(const MSG* value){(void)value;translated++;return TRUE;}
static int repaint(void* value,const WindowModalTick* tick){
 require(value==subject&&tick->abi==1&&tick->width==800&&tick->height==500&&tick->dpi==144&&tick->revision,105);callbacks++;
 require(subject->input.count==4&&subject->input.events[0].kind==INPUT_RESIZE&&subject->input.events[1].kind==INPUT_TEXT&&subject->input.events[2].kind==INPUT_RESIZE&&subject->input.events[3].kind==INPUT_TEXT,106);
 Input sentinel={.width=777};uint32_t error=777;
 require(platform_window_poll_wake(subject,0,0,NULL,&sentinel)==-5&&sentinel.width==777,107);
 require(platform_window_poll_modal(subject,0,0,NULL,&sentinel,&repaint,subject,&error)==-5&&sentinel.width==777,108);
 return fail_callback?-1:1;
}
static LRESULT WINAPI modal_dispatch(const MSG* value){
 require(value->message==WM_APP+123,109);HWND window=value->hwnd;
 window_proc(window,WM_ENTERSIZEMOVE,0,0);
 for(unsigned i=0;i<400;i++)window_proc(window,WM_SIZE,0,MAKELPARAM(700+i%100,450));
 window_proc(window,WM_CHAR,'a',0);window_proc(window,WM_SIZE,0,MAKELPARAM(800,500));window_proc(window,WM_CHAR,'b',0);
 require(subject->input.count==4&&!subject->input.overflow,110);
 window_proc(window,WM_TIMER,WINDOW_MODAL_TIMER,0);
 require(subject->input.count==4,111); // Repaint cannot drain or reinterpret input.
 window_proc(window,WM_EXITSIZEMOVE,0,0);return 0;
}
int main(void){
 require(window_controls_legacy_main()==0,112);created=destroyed=0;fake_active=NULL;memset(windows,0,sizeof(windows));
 WindowOptions opts=options();creation_dpi=144;subject=platform_window_open_options(&opts);require(subject!=NULL,113);
 require(platform_window_resize(subject,800,500)==1,114);subject->input.count=0;
 uint32_t width=777,height=888;require(platform_window_client_extent(subject,&width,&height)==1&&width==800&&height==500,115);
 fake(subject->window)->minimized=1;require(platform_window_client_extent(subject,&width,&height)==1&&!width&&!height,116);fake(subject->window)->minimized=0;
 DWORD owner=subject->thread;subject->thread=0;width=777;height=888;require(!platform_window_client_extent(subject,&width,&height)&&width==777&&height==888,117);subject->thread=owner;
 Input* batch=calloc(1,sizeof(Input));require(batch!=NULL,118);uint32_t error=999;script=1;
 require(platform_window_poll_modal(subject,0,0,NULL,batch,&repaint,subject,&error)==1&&!error&&callbacks==1&&batch->count==4&&translated==1,119);
 require(!subject->input.count&&!subject->modal.call&&!subject->modal.context&&!subject->modal.scope&&!subject->modal.timer&&timers_started==1&&timers_stopped==1,120);
 window_proc(subject->window,WM_TIMER,WINDOW_MODAL_TIMER,0);require(callbacks==1,121);
 script=1;fail_callback=1;
 require(platform_window_poll_modal(subject,0,0,NULL,batch,&repaint,subject,&error)==1&&error==2&&callbacks==2&&batch->count==4&&cancel_posts==1&&!subject->modal.call,122);
 script=1;fail_callback=0;fail_timer=1;
 require(platform_window_poll_modal(subject,0,0,NULL,batch,&repaint,subject,&error)==1&&error==1&&callbacks==2&&batch->count==4&&cancel_posts==2&&!subject->modal.scope,123);
 require(platform_window_modal_fact(0)==1&&platform_window_modal_fact(1)==32&&platform_window_modal_fact(2)==24&&platform_window_modal_fact(3)==16&&platform_window_modal_fact(4)==UINT32_MAX,124);
 free(batch);platform_window_close(subject);require(created==destroyed&&!owned_windows,125);
 puts("V224 modal actual-adapter checks passed: scoped timer/callback,400 resize coalescing plus barriers, queued input preserved, nested poll rejected, callback/timer faults retain batch, fresh/minimized/guarded extent and cleanup; no real windows");return 0;
}
