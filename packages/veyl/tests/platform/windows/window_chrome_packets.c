/* SDK-typed fake WinAPI only: no real windows, input, appearance or settings. */
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <windowsx.h>
#include <dwmapi.h>
#include <stdint.h>
#include <stddef.h>
#include <string.h>
#include <stdio.h>
#include <stdlib.h>
typedef struct NativeWindow NativeWindow;
#include "../../../src/platform/windows/native/window_controls.h"
struct NativeWindow {
 HWND window;DWORD thread;int closed,fullscreen;WindowOptions options;
 struct {int dirty;} input;
 WindowChromeLayout chrome_layout;WindowFrameStatus frame_appearance;
 uint32_t chrome_hover,chrome_pressed;int chrome_ready;
};
static int on_thread(NativeWindow* app){return app&&app->thread==7;}
#define WINDOW_CHROME_NO_EXPORTS
#include "../../../src/platform/windows/native/window_chrome.h"
static UINT dpi=96;static int maximized,fail_rect,fail_load,fail_lookup,fail_attribute;
static int origin_x=100,origin_y=200;
static unsigned metric_calls,default_calls,shows,posts,tracks,loads,unloads,dwm_calls;
static int last_show;static UINT last_post;static DWORD attrs[5],values[5];
static RECT client={0,0,640,480},outer={92,200,748,688};
static void check(int yes,int code){if(!yes){fprintf(stderr,"CHROME SDK/FAKE CHECK FAILED: %d\n",code);exit(code);}}
static BOOL WINAPI get_client(HWND window,LPRECT value){(void)window;if(fail_rect)return FALSE;*value=client;return TRUE;}
static BOOL WINAPI get_outer(HWND window,LPRECT value){(void)window;*value=outer;return TRUE;}
static BOOL WINAPI screen_client(HWND window,LPPOINT point){(void)window;point->x-=origin_x;point->y-=origin_y;return TRUE;}
static UINT WINAPI get_dpi(HWND window){(void)window;return dpi;}
static int WINAPI metrics(int kind,UINT scale){metric_calls++;return (kind==SM_CXPADDEDBORDER?2:6)*(int)scale/96;}
static BOOL WINAPI zoomed(HWND window){(void)window;return maximized;}
static LRESULT WINAPI default_proc(HWND window,UINT msg,WPARAM wp,LPARAM lp){
 (void)window;default_calls++;
 if(msg==WM_NCCALCSIZE&&wp){NCCALCSIZE_PARAMS* p=(NCCALCSIZE_PARAMS*)lp;p->rgrc[0].left+=8;p->rgrc[0].top+=38;p->rgrc[0].right-=8;p->rgrc[0].bottom-=8;}
 return 0;
}
static BOOL WINAPI track(LPTRACKMOUSEEVENT value){check(value->dwFlags==(TME_LEAVE|TME_NONCLIENT),1);tracks++;return TRUE;}
static BOOL WINAPI show(HWND window,int command){(void)window;shows++;last_show=command;return TRUE;}
static BOOL WINAPI post(HWND window,UINT message,WPARAM wp,LPARAM lp){(void)window;(void)wp;(void)lp;posts++;last_post=message;return TRUE;}
static BOOL WINAPI adjust(LPRECT rect,DWORD style,BOOL menu,DWORD ex,UINT scale){
 (void)style;(void)menu;(void)ex;int frame=8*(int)scale/96;rect->left-=frame;rect->right+=frame;rect->top-=frame;rect->bottom+=frame;return TRUE;
}
static HRESULT WINAPI dwm_set(HWND window,DWORD attribute,LPCVOID data,DWORD size){
 (void)window;check(size==4&&dwm_calls<5,2);attrs[dwm_calls]=attribute;memcpy(&values[dwm_calls],data,4);dwm_calls++;
 return (int)attribute==fail_attribute?E_NOTIMPL:S_OK;
}
static HMODULE WINAPI load(LPCWSTR name,HANDLE file,DWORD flags){check(!wcscmp(name,L"dwmapi.dll")&&!file&&flags==LOAD_LIBRARY_SEARCH_SYSTEM32,3);loads++;return fail_load?NULL:(HMODULE)(uintptr_t)4;}
static FARPROC WINAPI lookup(HMODULE module,LPCSTR name){check(module==(HMODULE)(uintptr_t)4&&!strcmp(name,"DwmSetWindowAttribute"),4);WindowDwmSet fn=&dwm_set;FARPROC result;memcpy(&result,&fn,sizeof(result));return fail_lookup?NULL:result;}
static BOOL WINAPI unload(HMODULE module){check(module==(HMODULE)(uintptr_t)4,5);unloads++;return TRUE;}
static const WindowChromeApi api={get_client,get_outer,screen_client,get_dpi,metrics,zoomed,default_proc,track,show,post,adjust,load,lookup,unload};
static LPARAM point(int x,int y){return MAKELPARAM((WORD)(x+origin_x),(WORD)(y+origin_y));}
static LRESULT hit(NativeWindow* app,int x,int y){LRESULT result=-999;check(chrome_message(&api,app,WM_NCHITTEST,0,point(x,y),&result),6);return result;}
static WindowChromeLayout layout(void){
 WindowChromeLayout value={0};value.abi=1;value.width=640;value.height=480;value.dpi=96;value.count=5;
 value.regions[0]=(WindowChromeRegion){0,0,640,40,1};value.regions[1]=(WindowChromeRegion){50,0,100,40,0};
 value.regions[2]=(WindowChromeRegion){500,0,40,40,2};value.regions[3]=(WindowChromeRegion){540,0,40,40,3};value.regions[4]=(WindowChromeRegion){580,0,40,40,4};return value;
}
_Static_assert(sizeof(WindowChromeRegion)==20&&sizeof(WindowChromeLayout)==660&&sizeof(WindowChromeStatus)==36,"chrome private packet facts");
_Static_assert(sizeof(WindowFrameAppearance)==36&&sizeof(WindowFrameStatus)==48&&offsetof(WindowFrameStatus,accepted)==44,"appearance private packet facts");
_Static_assert(DWMWA_USE_IMMERSIVE_DARK_MODE==20&&DWMWA_WINDOW_CORNER_PREFERENCE==33&&DWMWA_BORDER_COLOR==34&&DWMWA_CAPTION_COLOR==35&&DWMWA_TEXT_COLOR==36,"DWM SDK attribute facts");
_Static_assert(DWMWCP_DEFAULT==0&&DWMWCP_DONOTROUND==1&&DWMWCP_ROUND==2&&DWMWCP_ROUNDSMALL==3,"DWM SDK corner facts");
int main(void){
 NativeWindow app={0};app.window=(HWND)(uintptr_t)1;app.thread=7;app.options.flags=WINDOW_CLIENT_CHROME|WINDOW_RESIZABLE|WINDOW_MINIMIZABLE;
 WindowChromeLayout value=layout();check(chrome_set(&api,&app,&value)==1,10);value.regions[0].x=999;check(app.chrome_layout.regions[0].x==0,11);value=layout();
 check(hit(&app,200,20)==HTCAPTION&&hit(&app,100,20)==HTCLIENT&&hit(&app,520,20)==HTMINBUTTON&&hit(&app,560,20)==HTMAXBUTTON&&hit(&app,600,20)==HTCLOSE,12);
 origin_x=-300;origin_y=-200;check(hit(&app,200,20)==HTCAPTION,50);origin_x=100;origin_y=200;
 value.regions[1].x=50.5f;value.regions[1].width=99.5f;check(chrome_set(&api,&app,&value)==1&&hit(&app,50,20)==HTCAPTION&&hit(&app,51,20)==HTCLIENT&&hit(&app,150,20)==HTCAPTION,51);value=layout();chrome_set(&api,&app,&value);
 check(hit(&app,200,2)==HTTOP&&hit(&app,-3,2)==HTTOPLEFT&&hit(&app,639,2)==HTTOPRIGHT&&hit(&app,600,8)==HTTOP,13);
 LRESULT result=123;check(!chrome_message(&api,&app,WM_NCHITTEST,0,point(-3,200),&result)&&result==123,14);
 check(!chrome_message(&api,&app,WM_NCLBUTTONDBLCLK,HTCAPTION,point(200,20),&result)&&!chrome_message(&api,&app,WM_NCRBUTTONDOWN,HTCAPTION,point(200,20),&result),52);
 maximized=1;check(hit(&app,200,2)==HTCAPTION,15);
 NCCALCSIZE_PARAMS calc={0};calc.rgrc[0]=(RECT){10,20,710,520};
 check(chrome_message(&api,&app,WM_NCCALCSIZE,TRUE,(LPARAM)&calc,&result)&&calc.rgrc[0].top==28&&calc.rgrc[0].left==18&&calc.rgrc[0].bottom==512,16);
 maximized=0;calc.rgrc[0]=(RECT){10,20,710,520};check(chrome_message(&api,&app,WM_NCCALCSIZE,TRUE,(LPARAM)&calc,&result)&&calc.rgrc[0].top==20,17);
 check(!chrome_message(&api,&app,WM_NCCALCSIZE,FALSE,(LPARAM)&calc,&result),18);
 RECT rect={0,0,640,480};check(chrome_adjust_rect(&api,&app.options,&rect,0,0,96)&&rect.left==-8&&rect.top==0&&rect.right==648&&rect.bottom==488,19);
 app.fullscreen=1;check(!chrome_message(&api,&app,WM_NCHITTEST,0,point(200,20),&result)&&chrome_set(&api,&app,&value)==-3,20);app.fullscreen=0;
 app.options.flags&=~(uint32_t)(WINDOW_RESIZABLE|WINDOW_MINIMIZABLE);check(hit(&app,520,20)==HTCAPTION&&hit(&app,560,20)==HTCAPTION&&hit(&app,200,2)==HTCAPTION,21);app.options.flags|=WINDOW_RESIZABLE|WINDOW_MINIMIZABLE;
 /* V258: bit256 is a private opt-out so legacy zero/default flags still drag. */
 app.options.flags|=256U;
 check(hit(&app,200,20)==HTCLIENT&&hit(&app,520,20)==HTMINBUTTON&&hit(&app,560,20)==HTMAXBUTTON&&hit(&app,600,20)==HTCLOSE,55);
 check(hit(&app,200,2)==HTTOP,56);
 app.options.flags&=~(uint32_t)(WINDOW_RESIZABLE|WINDOW_MINIMIZABLE);
 check(hit(&app,520,20)==HTNOWHERE&&hit(&app,560,20)==HTNOWHERE&&hit(&app,200,20)==HTCLIENT,57);
 app.options.flags&=~256U;app.options.flags|=WINDOW_RESIZABLE|WINDOW_MINIMIZABLE;
 check(!chrome_message(&api,&app,WM_NCMOUSEMOVE,HTMAXBUTTON,point(560,20),&result)&&app.chrome_hover==3&&tracks==1,22);
 check(chrome_message(&api,&app,WM_NCLBUTTONDOWN,HTMAXBUTTON,point(560,20),&result)&&app.chrome_pressed==3&&shows==0,23);
 app.input.dirty=0;check(chrome_set(&api,&app,&value)==1&&app.chrome_pressed==3&&app.chrome_hover==3&&!app.input.dirty,54);
 check(chrome_message(&api,&app,WM_NCLBUTTONUP,HTMAXBUTTON,point(560,20),&result)&&shows==1&&last_show==SW_MAXIMIZE&&!app.chrome_pressed,24);
 maximized=1;chrome_message(&api,&app,WM_NCLBUTTONDOWN,HTMAXBUTTON,point(560,20),&result);chrome_message(&api,&app,WM_NCLBUTTONUP,HTMAXBUTTON,point(560,20),&result);check(last_show==SW_RESTORE,25);maximized=0;
 chrome_message(&api,&app,WM_NCLBUTTONDOWN,HTMINBUTTON,point(520,20),&result);chrome_message(&api,&app,WM_NCLBUTTONUP,HTMINBUTTON,point(520,20),&result);check(last_show==SW_MINIMIZE,26);
 chrome_message(&api,&app,WM_NCLBUTTONDOWN,HTCLOSE,point(600,20),&result);chrome_message(&api,&app,WM_NCLBUTTONUP,HTMINBUTTON,point(520,20),&result);check(!posts,27);
 chrome_message(&api,&app,WM_NCLBUTTONDOWN,HTCLOSE,point(600,20),&result);chrome_message(&api,&app,WM_NCLBUTTONUP,HTCLOSE,point(600,20),&result);check(posts==1&&last_post==WM_CLOSE,28);
 chrome_message(&api,&app,WM_NCLBUTTONDOWN,HTCLOSE,point(600,20),&result);chrome_message(&api,&app,WM_CANCELMODE,0,0,&result);check(!app.chrome_pressed,29);
 chrome_message(&api,&app,WM_NCMOUSELEAVE,0,0,&result);check(!app.chrome_hover,30);
 chrome_message(&api,&app,WM_NCLBUTTONDOWN,HTCLOSE,point(600,20),&result);client.right=641;
 check(!chrome_message(&api,&app,WM_NCLBUTTONUP,HTCLOSE,point(600,20),&result)&&posts==1&&!app.chrome_ready,53);client.right=640;chrome_set(&api,&app,&value);
 uint32_t short_version=2;WindowChromeLayout prior=app.chrome_layout;
 check(chrome_set(&api,&app,(WindowChromeLayout*)&short_version)==-1&&!memcmp(&prior,&app.chrome_layout,sizeof(prior)),31);
 value.count=33;check(chrome_set(&api,&app,&value)==-1&&!memcmp(&prior,&app.chrome_layout,sizeof(prior)),32);value=layout();value.dpi=144;
 check(chrome_set(&api,&app,&value)==-2&&!memcmp(&prior,&app.chrome_layout,sizeof(prior)),33);value=layout();
 fail_rect=1;WindowChromeStatus status={0},before;status.width=777;before=status;
 check(chrome_query(&api,&app,&status)==-1&&!memcmp(&status,&before,sizeof(status))&&chrome_set(&api,&app,&value)==-1,34);fail_rect=0;
 app.thread=8;check(!chrome_set(&api,&app,&value)&&!chrome_query(&api,&app,&status)&&status.width==777,35);app.thread=7;
 for(UINT scale=96;scale<=192;scale+=48){dpi=scale;chrome_message(&api,&app,WM_DPICHANGED,0,0,&result);check(!app.chrome_ready&&!app.chrome_layout.count,36);value.dpi=scale;check(chrome_set(&api,&app,&value)==1,37);}
 dpi=96;check(chrome_query(&api,&app,&status)==1&&!status.ready&&!status.count,38);value.dpi=96;chrome_set(&api,&app,&value);chrome_message(&api,&app,WM_SIZE,0,0,&result);check(!app.chrome_ready,39);
 app.options.flags=0;check(chrome_set(&api,&app,&value)==-3&&!chrome_message(&api,&app,WM_NCCALCSIZE,TRUE,(LPARAM)&calc,&result),40);app.options.flags=WINDOW_CLIENT_CHROME;
 WindowFrameAppearance appearance={.abi=1,.dark=1,.corners=2,.border_mode=1,.border_rgb=0x224466,.text_mode=1,.text_rgb=0xabcdef};uint32_t accepted=999;
 check(frame_set(&api,&app,&appearance,&accepted)==1&&accepted==31&&loads==1&&unloads==1&&dwm_calls==5,41);
 check(attrs[0]==20&&attrs[1]==33&&values[0]==1&&values[1]==2&&values[2]==0x664422&&values[3]==0xffffffffU&&values[4]==0xefcdab,42);
 fail_attribute=34;dwm_calls=0;check(frame_set(&api,&app,&appearance,&accepted)==1&&accepted==27&&app.frame_appearance.configured&&app.frame_appearance.requested.border_rgb==0x224466,43);
 unsigned load_count=loads;accepted=999;check(frame_set(&api,&app,(WindowFrameAppearance*)&short_version,&accepted)==-1&&accepted==999&&loads==load_count,44);
 appearance.caption_mode=2;check(frame_set(&api,&app,&appearance,&accepted)==-1&&loads==load_count,45);appearance.caption_mode=0;
 fail_load=1;check(frame_set(&api,&app,&appearance,&accepted)==1&&!accepted&&unloads==2,46);fail_load=0;fail_lookup=1;check(frame_set(&api,&app,&appearance,&accepted)==1&&!accepted&&unloads==3,47);
 app.closed=1;accepted=777;check(!frame_set(&api,&app,&appearance,&accepted)&&accepted==777&&!chrome_query(&api,&app,&status),48);
 check(metric_calls&&default_calls,49);
 puts("Window chrome SDK/fake checks passed: copied/stale geometry, source nonclient regions/frame metrics, native buttons/snap hit, DWM attribute facts/partial acceptance and cleanup; no desktop");return 0;
}
