// SDK-typed deterministic timer tests. No real window, timer, input or settings.
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <stdint.h>
#include <stddef.h>
#include <stdio.h>
#include <stdlib.h>
#include "../../../src/platform/windows/native/window_modal.h"
static uint32_t sets,kills,posts;static int visible=1,iconic,fail_set,fail_client;static UINT last_interval;
static UINT_PTR WINAPI set_timer(HWND window,UINT_PTR id,UINT interval,TIMERPROC call){(void)window;if(call)abort();sets++;last_interval=interval;return fail_set?0:id;}
static BOOL WINAPI kill_timer(HWND window,UINT_PTR id){(void)window;if(id!=WINDOW_MODAL_TIMER)abort();kills++;return TRUE;}
static BOOL WINAPI is_visible(HWND window){(void)window;return visible;}
static BOOL WINAPI is_iconic(HWND window){(void)window;return iconic;}
static BOOL WINAPI client_rect(HWND window,LPRECT value){(void)window;if(fail_client)return FALSE;*value=(RECT){0,0,640,480};return TRUE;}
static UINT WINAPI dpi(HWND window){(void)window;return 144;}
static BOOL WINAPI post(HWND window,UINT msg,WPARAM wp,LPARAM lp){(void)window;if(msg!=WM_CANCELMODE||wp||lp)abort();posts++;return TRUE;}
static const WindowModalApi api={set_timer,kill_timer,is_visible,is_iconic,client_rect,dpi,post};
typedef struct {WindowModal* state;WindowModal* other;WindowModalCoordinator* thread;uint32_t calls,presents;int result,reenter,dirty;} Context;
static void check(int yes,int code){if(!yes){fprintf(stderr,"MODAL SDK CHECK FAILED: %d\n",code);exit(code);}}
static int repaint(void* value,const WindowModalTick* tick){
 Context* ctx=value;ctx->calls++;check(tick->abi==1&&tick->width==640&&tick->height==480&&tick->dpi==144,1);
 if(ctx->reenter){
  uint32_t calls=ctx->calls;window_modal_message(&api,ctx->state,ctx->thread,(HWND)(uintptr_t)1,WM_TIMER,WINDOW_MODAL_TIMER,1);
  if(ctx->other)window_modal_message(&api,ctx->other,ctx->thread,(HWND)(uintptr_t)2,WM_TIMER,WINDOW_MODAL_TIMER,1);
  check(ctx->calls==calls,2);
 }
 if(ctx->dirty)window_modal_dirty(&api,ctx->state,(HWND)(uintptr_t)1);
 if(ctx->result==1)ctx->presents++;return ctx->result;
}
_Static_assert(sizeof(WindowModalTick)==32&&offsetof(WindowModalTick,revision)==24,"modal private ABI packet");
int main(void){
 HWND window=(HWND)(uintptr_t)1;WindowModal state={0},other={0};WindowModalCoordinator thread={0};Context ctx={.state=&state,.thread=&thread,.result=1};
 check(window_modal_begin(&api,&state,&thread,window,&repaint,&ctx)&&!state.timer&&!sets,10);
 check(!window_modal_begin(&api,&state,&thread,window,&repaint,&ctx),11);
 window_modal_message(&api,&state,&thread,window,WM_ENTERSIZEMOVE,0,1);check(sets==1&&last_interval==16&&state.timer==WINDOW_MODAL_TIMER,12);
 window_modal_message(&api,&state,&thread,window,WM_ENTERSIZEMOVE,0,1);check(sets==1,13);
 window_modal_message(&api,&state,&thread,window,WM_ENTERMENULOOP,0,1);window_modal_message(&api,&state,&thread,window,WM_EXITSIZEMOVE,0,1);check(!kills&&state.timer,14);
 window_modal_message(&api,&state,&thread,window,WM_TIMER,WINDOW_MODAL_TIMER,0);check(!ctx.calls&&state.need_present,15);
 window_modal_message(&api,&state,&thread,window,WM_TIMER,WINDOW_MODAL_TIMER,1);check(ctx.calls==1&&ctx.presents==1&&!state.need_present&&!thread.running,16);
 ctx.result=0;for(int i=0;i<50;i++)window_modal_message(&api,&state,&thread,window,WM_TIMER,WINDOW_MODAL_TIMER,1);check(ctx.calls==51&&ctx.presents==1&&sets==1,17);
 Context second={.state=&other,.thread=&thread,.result=1};check(window_modal_begin(&api,&other,&thread,(HWND)(uintptr_t)2,&repaint,&second),18);window_modal_message(&api,&other,&thread,(HWND)(uintptr_t)2,WM_ENTERSIZEMOVE,0,1);
 ctx.other=&other;ctx.reenter=1;ctx.result=1;window_modal_message(&api,&state,&thread,window,WM_TIMER,WINDOW_MODAL_TIMER,1);check(!second.calls&&!thread.running,19);
 ctx.reenter=0;ctx.dirty=1;window_modal_message(&api,&state,&thread,window,WM_TIMER,WINDOW_MODAL_TIMER,1);check(state.need_present,20);ctx.dirty=0;
 window_modal_message(&api,&state,&thread,window,WM_TIMER,WINDOW_MODAL_TIMER,1);check(!state.need_present,21);
 iconic=1;uint32_t before=ctx.calls;window_modal_message(&api,&state,&thread,window,WM_TIMER,WINDOW_MODAL_TIMER,1);check(ctx.calls==before&&!state.timer,22);iconic=0;
 window_modal_message(&api,&state,&thread,window,WM_SIZE,0,1);check(state.timer!=0,23);
 visible=0;window_modal_message(&api,&state,&thread,window,WM_TIMER,WINDOW_MODAL_TIMER,1);check(!state.timer&&ctx.calls==before,24);visible=1;
 window_modal_message(&api,&state,&thread,window,WM_SHOWWINDOW,0,1);check(state.timer!=0,25);
 window_modal_message(&api,&state,&thread,window,WM_EXITMENULOOP,0,1);check(!state.timer&&!state.menus,26);
 check(!window_modal_message(&api,&state,&thread,window,WM_TIMER,0,1),27);
 check(!window_modal_end(&api,&state,window)&&!state.call&&!state.context&&!state.scope,28);
 before=ctx.calls;window_modal_message(&api,&state,&thread,window,WM_TIMER,WINDOW_MODAL_TIMER,1);check(ctx.calls==before,29);
 window_modal_end(&api,&other,(HWND)(uintptr_t)2);
 state=(WindowModal){0};fail_set=1;check(window_modal_begin(&api,&state,&thread,window,&repaint,&ctx),30);window_modal_message(&api,&state,&thread,window,WM_ENTERSIZEMOVE,0,1);check(state.failed==1&&!state.timer&&posts,31);check(window_modal_end(&api,&state,window)==1,32);fail_set=0;
 state=(WindowModal){0};check(window_modal_begin(&api,&state,&thread,window,&repaint,&ctx),33);window_modal_message(&api,&state,&thread,window,WM_ENTERSIZEMOVE,0,1);ctx.result=-1;window_modal_message(&api,&state,&thread,window,WM_TIMER,WINDOW_MODAL_TIMER,1);check(state.failed==2&&!state.timer&&!thread.running,34);window_modal_end(&api,&state,window);
 state=(WindowModal){0};ctx.result=1;check(window_modal_begin(&api,&state,&thread,window,&repaint,&ctx),35);window_modal_message(&api,&state,&thread,window,WM_ENTERSIZEMOVE,0,1);fail_client=1;before=ctx.calls;window_modal_message(&api,&state,&thread,window,WM_TIMER,WINDOW_MODAL_TIMER,1);check(state.failed==3&&ctx.calls==before&&!state.timer,36);fail_client=0;window_modal_end(&api,&state,window);
 state=(WindowModal){0};check(window_modal_begin(&api,&state,&thread,window,&repaint,&ctx),37);window_modal_message(&api,&state,&thread,window,WM_ENTERSIZEMOVE,0,1);window_modal_message(&api,&state,&thread,window,WM_CLOSE,0,1);check(!state.scope&&!state.timer&&!state.call&&!state.context,38);
 state.serial=UINT64_MAX;check(!window_modal_begin(&api,&state,&thread,window,&repaint,&ctx),39);
 puts("Window modal SDK/fake checks passed: one scoped16ms timer, nestedmenu/size lifetime, no idle presents, same/cross-window reentry, repaint revision, key deferral, minimized/hidden/failure/close cleanup; no real timer");return 0;
}
