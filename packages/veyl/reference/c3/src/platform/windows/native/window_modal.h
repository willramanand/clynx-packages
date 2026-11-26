/* Original checked C modal adapter; timing/draw coordination adapts pinned
 * GPUI Windows events.rs f0d896f2, Zed Industries, Apache-2.0. The callback
 * borrows one native-poll stack scope; no App/renderer ownership is stored. */
#pragma once
#include <stdint.h>
enum { WINDOW_MODAL_INTERVAL=16 };
#define WINDOW_MODAL_TIMER ((UINT_PTR)0x47505549U)
#ifndef WINDOW_MODAL_PACKET_DEFINED
#define WINDOW_MODAL_PACKET_DEFINED 1
typedef struct {uint32_t abi,width,height,dpi,flags;uint64_t revision;} WindowModalTick;
typedef int (*WindowModalCall)(void*,const WindowModalTick*);
#endif
typedef struct {
 WindowModalCall call;void* context;UINT_PTR timer;
 uint64_t serial,revision;uint32_t size_move,menus,scope,running,failed,need_present;
} WindowModal;
typedef struct {uint32_t running;} WindowModalCoordinator;
typedef struct {
 UINT_PTR (WINAPI *set_timer)(HWND,UINT_PTR,UINT,TIMERPROC);
 BOOL (WINAPI *kill_timer)(HWND,UINT_PTR);
 BOOL (WINAPI *visible)(HWND);
 BOOL (WINAPI *iconic)(HWND);
 BOOL (WINAPI *client_rect)(HWND,LPRECT);
 UINT (WINAPI *dpi)(HWND);
 BOOL (WINAPI *post)(HWND,UINT,WPARAM,LPARAM);
} WindowModalApi;
static void window_modal_stop(const WindowModalApi* api,WindowModal* state,HWND window){
 UINT_PTR timer=state->timer;state->timer=0;if(timer)(void)api->kill_timer(window,timer);
}
static void window_modal_fail(const WindowModalApi* api,WindowModal* state,HWND window,uint32_t error){
 if(!state->failed)state->failed=error;window_modal_stop(api,state,window);
 /* Ask the existing DefWindowProc modal loop to unwind. This is a control
  * message, not synthetic mouse/keyboard input; input remains queued. */
 (void)api->post(window,WM_CANCELMODE,0,0);
}
static void window_modal_arm(const WindowModalApi* api,WindowModal* state,HWND window){
 if(!state->scope||!state->call||state->failed||state->timer||(!state->size_move&&!state->menus)||!api->visible(window)||api->iconic(window))return;
 state->timer=api->set_timer(window,WINDOW_MODAL_TIMER,WINDOW_MODAL_INTERVAL,NULL);
 if(!state->timer)window_modal_fail(api,state,window,1);
}
static int window_modal_begin(const WindowModalApi* api,WindowModal* state,WindowModalCoordinator* thread,HWND window,WindowModalCall call,void* context){
 if(!window||!call||!context||state->scope||thread->running||state->serial==UINT64_MAX)return 0;
 state->scope=1;state->serial++;state->revision=1;state->failed=0;state->running=0;
 state->call=call;state->context=context;window_modal_arm(api,state,window);return 1;
}
static uint32_t window_modal_end(const WindowModalApi* api,WindowModal* state,HWND window){
 uint32_t error=state->failed;
 /* Revoke borrowed authority before KillTimer can cause other dispatch. */
 state->call=NULL;state->context=NULL;state->scope=0;window_modal_stop(api,state,window);return error;
}
static void window_modal_dirty(const WindowModalApi* api,WindowModal* state,HWND window){
 state->need_present=1;
 if(state->scope){if(state->revision==UINT64_MAX){window_modal_fail(api,state,window,4);return;}state->revision++;}
 window_modal_arm(api,state,window);
}
static int window_modal_message(const WindowModalApi* api,WindowModal* state,WindowModalCoordinator* thread,HWND window,UINT msg,WPARAM wp,int may_repaint){
 switch(msg){
 case WM_ENTERSIZEMOVE:state->size_move=1;window_modal_dirty(api,state,window);return 0;
 case WM_ENTERMENULOOP:
  if(state->menus==16){window_modal_fail(api,state,window,4);return 0;}state->menus++;window_modal_arm(api,state,window);return 0;
 case WM_EXITSIZEMOVE:state->size_move=0;if(!state->menus)window_modal_stop(api,state,window);return 0;
 case WM_EXITMENULOOP:if(state->menus)state->menus--;if(!state->menus&&!state->size_move)window_modal_stop(api,state,window);return 0;
 case WM_SIZE:case WM_DPICHANGED:case WM_PAINT:case WM_SHOWWINDOW:
  window_modal_dirty(api,state,window);return 0;
 case WM_CLOSE:case WM_DESTROY:case WM_NCDESTROY:
  (void)window_modal_end(api,state,window);return 0;
 case WM_TIMER:
  if(wp!=WINDOW_MODAL_TIMER&&(!state->timer||wp!=state->timer))return 0;
  /* A stale queued timer is consumed without following retired context. */
  if(!state->scope||!state->call||state->failed||(!state->size_move&&!state->menus))return 1;
  if(!api->visible(window)||api->iconic(window)){window_modal_stop(api,state,window);return 1;}
  if(!may_repaint||state->running||thread->running)return 1;
  RECT client;
  if(!api->client_rect(window,&client)||client.right<0||client.bottom<0||client.right>16384||client.bottom>16384){window_modal_fail(api,state,window,3);return 1;}
  if(!client.right||!client.bottom){window_modal_stop(api,state,window);return 1;}
  UINT dpi=api->dpi(window);if(!dpi)dpi=96;if(dpi>9600){window_modal_fail(api,state,window,3);return 1;}
  WindowModalTick tick={1,(uint32_t)client.right,(uint32_t)client.bottom,dpi,state->need_present,state->revision};
  state->running=thread->running=1;
  int result=state->call(state->context,&tick);
  thread->running=state->running=0;
  if(result<0)window_modal_fail(api,state,window,2);
  else if(result==3){window_modal_stop(api,state,window);state->call=NULL;state->context=NULL;(void)api->post(window,WM_CANCELMODE,0,0);}
  else if(result==1&&state->revision==tick.revision)state->need_present=0;
  return 1;
 default:return 0;
 }
}
