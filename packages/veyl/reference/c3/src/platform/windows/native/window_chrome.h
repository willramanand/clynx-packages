/* Client-frame behavior adapts pinned GPUI Windows events.rs f0d896f2,
 * Copyright Zed Industries, Apache-2.0. Copied regions/checked ABI are original.
 * No HWND, Win32 hit codes, DLL symbols or borrowed callback enters public C3. */
#pragma once
#include <math.h>
typedef HRESULT (WINAPI *WindowDwmSet)(HWND,DWORD,LPCVOID,DWORD);
typedef struct {
 BOOL (WINAPI *client_rect)(HWND,LPRECT);
 BOOL (WINAPI *window_rect)(HWND,LPRECT);
 BOOL (WINAPI *screen_to_client)(HWND,LPPOINT);
 UINT (WINAPI *dpi)(HWND);
 int (WINAPI *metrics)(int,UINT);
 BOOL (WINAPI *zoomed)(HWND);
 LRESULT (WINAPI *default_proc)(HWND,UINT,WPARAM,LPARAM);
 BOOL (WINAPI *track)(LPTRACKMOUSEEVENT);
 BOOL (WINAPI *show)(HWND,int);
 BOOL (WINAPI *post)(HWND,UINT,WPARAM,LPARAM);
 BOOL (WINAPI *adjust)(LPRECT,DWORD,BOOL,DWORD,UINT);
 HMODULE (WINAPI *load)(LPCWSTR,HANDLE,DWORD);
 FARPROC (WINAPI *lookup)(HMODULE,LPCSTR);
 BOOL (WINAPI *unload)(HMODULE);
} WindowChromeApi;
static UINT chrome_dpi(const WindowChromeApi* api,HWND window) {UINT dpi=api->dpi(window);return dpi ? dpi : 96;}
static void chrome_invalidate(NativeWindow* app) {
 app->chrome_ready=0;app->chrome_layout.count=0;app->chrome_hover=app->chrome_pressed=0;
}
static int chrome_adjust_rect(const WindowChromeApi* api,const WindowOptions* options,RECT* rect,DWORD style,DWORD ex,UINT dpi) {
 if(!api->adjust(rect,style,FALSE,ex,dpi))return 0;
 /* NCCALCSIZE restores the top edge only; side/bottom OS frame remains. */
 if(options->flags&WINDOW_CLIENT_CHROME)rect->top=0;
 return 1;
}
static int chrome_bounds_valid(const WindowChromeRegion* r) {
 return r->hit<=4 && isfinite(r->x)&&isfinite(r->y)&&isfinite(r->width)&&isfinite(r->height)&&
 r->width>=0&&r->height>=0&&fabs((double)r->x)<=16384&&fabs((double)r->y)<=16384&&r->width<=16384&&r->height<=16384&&
 fabs((double)r->x+r->width)<=32768&&fabs((double)r->y+r->height)<=32768;
}
static int chrome_layout_valid(const WindowChromeLayout* value) {
 /* Admit the version before any trailing packet field, including short callers. */
 if(!value || value->abi!=1)return 0;
 if(value->count>32||value->width>16384||value->height>16384||!value->dpi||value->dpi>9600||
    (value->count&&(!value->width||!value->height)))return 0;
 for(uint32_t i=0;i<value->count;i++)if(!chrome_bounds_valid(&value->regions[i]))return 0;
 return 1;
}
static int chrome_metrics(const WindowChromeApi* api,NativeWindow* app,uint32_t* width,uint32_t* height,uint32_t* dpi) {
 RECT rect;if(!api->client_rect(app->window,&rect)||rect.right<0||rect.bottom<0||rect.right>16384||rect.bottom>16384)return 0;
 *width=(uint32_t)rect.right;*height=(uint32_t)rect.bottom;*dpi=chrome_dpi(api,app->window);return *dpi<=9600;
}
static int chrome_current(const WindowChromeApi* api,NativeWindow* app) {
 uint32_t width,height,dpi;
 if(!app->chrome_ready)return 0;
 if(!chrome_metrics(api,app,&width,&height,&dpi)||width!=app->chrome_layout.width||height!=app->chrome_layout.height||dpi!=app->chrome_layout.dpi){chrome_invalidate(app);return 0;}
 return 1;
}
static int chrome_same_layout(const WindowChromeLayout* a,const WindowChromeLayout* b) {
 if(a->width!=b->width||a->height!=b->height||a->dpi!=b->dpi||a->count!=b->count)return 0;
 for(uint32_t i=0;i<a->count;i++){
  const WindowChromeRegion* x=&a->regions[i];const WindowChromeRegion* y=&b->regions[i];
  if(x->hit!=y->hit||x->x!=y->x||x->y!=y->y||x->width!=y->width||x->height!=y->height)return 0;
 }
 return 1;
}
static int chrome_set(const WindowChromeApi* api,NativeWindow* app,const WindowChromeLayout* value) {
 if(!on_thread(app)||!app->window||app->closed)return 0;
 if(!chrome_layout_valid(value))return -1;
 if(!(app->options.flags&WINDOW_CLIENT_CHROME)||app->fullscreen)return -3;
 uint32_t width,height,dpi;if(!chrome_metrics(api,app,&width,&height,&dpi))return -1;
 if(value->width!=width||value->height!=height||value->dpi!=dpi)return -2;
 // A redraw may republish the same geometry between NC down/up. Preserve the
 // active press/hover and avoid another dirty wake for that unchanged authority.
 if(app->chrome_ready&&chrome_same_layout(&app->chrome_layout,value))return 1;
 app->chrome_layout=*value;app->chrome_ready=1;app->chrome_hover=app->chrome_pressed=0;app->input.dirty=1;return 1;
}
static int chrome_query(const WindowChromeApi* api,NativeWindow* app,WindowChromeStatus* output) {
 if(!on_thread(app)||!app->window||app->closed||!output)return 0;
 WindowChromeStatus staged={0};staged.abi=1;staged.mode=(app->options.flags&WINDOW_CLIENT_CHROME)!=0;
 if(!chrome_metrics(api,app,&staged.width,&staged.height,&staged.dpi))return -1;
 if(staged.mode&&!app->fullscreen&&chrome_current(api,app)){staged.ready=1;staged.count=app->chrome_layout.count;staged.hover=app->chrome_hover;staged.pressed=app->chrome_pressed;}
 *output=staged;return 1;
}
static int chrome_point(const WindowChromeApi* api,NativeWindow* app,LPARAM lp,POINT* point) {
 point->x=GET_X_LPARAM(lp);point->y=GET_Y_LPARAM(lp);return api->screen_to_client(app->window,point)!=FALSE;
}
static uint32_t chrome_region(const WindowChromeApi* api,NativeWindow* app,POINT point) {
 if(!chrome_current(api,app)||point.x<0||point.y<0||(uint32_t)point.x>=app->chrome_layout.width||(uint32_t)point.y>=app->chrome_layout.height)return 0;
 uint32_t result=0;
 for(uint32_t i=0;i<app->chrome_layout.count;i++){
  const WindowChromeRegion* r=&app->chrome_layout.regions[i];
  if((double)point.x>=r->x&&(double)point.y>=r->y&&(double)point.x<(double)r->x+r->width&&(double)point.y<(double)r->y+r->height)result=r->hit;
 }
 return result;
}
static uint32_t chrome_hit_kind(WPARAM hit) {
 switch(hit){case HTCAPTION:return 1;case HTMINBUTTON:return 2;case HTMAXBUTTON:return 3;case HTCLOSE:return 4;default:return 0;}
}
static int chrome_message(const WindowChromeApi* api,NativeWindow* app,UINT msg,WPARAM wp,LPARAM lp,LRESULT* output) {
 if(!(app->options.flags&WINDOW_CLIENT_CHROME))return 0;
 if(msg==WM_DPICHANGED||msg==WM_SIZE){chrome_invalidate(app);return 0;}
 if(msg==WM_CANCELMODE||msg==WM_KILLFOCUS){if(app->chrome_pressed){app->chrome_pressed=0;app->input.dirty=1;}return 0;}
 if(app->fullscreen)return 0;
 switch(msg){
 case WM_NCCALCSIZE:
  if(wp&&lp){NCCALCSIZE_PARAMS* params=(NCCALCSIZE_PARAMS*)lp;LONG top=params->rgrc[0].top;
   LRESULT result=api->default_proc(app->window,msg,wp,lp);params->rgrc[0].top=top;
   if(api->zoomed(app->window))params->rgrc[0].top+=api->metrics(SM_CXSIZEFRAME,chrome_dpi(api,app->window))+api->metrics(SM_CXPADDEDBORDER,chrome_dpi(api,app->window));
   *output=result;return 1;}break;
 case WM_NCHITTEST:{
  POINT point;if(!chrome_point(api,app,lp,&point))break;
  UINT dpi=chrome_dpi(api,app->window);
  /* Pinned GPUI uses X thickness for the top strip and Y for corner width. */
  int fy=api->metrics(SM_CXSIZEFRAME,dpi)+api->metrics(SM_CXPADDEDBORDER,dpi);
  int fx=api->metrics(SM_CYSIZEFRAME,dpi)+api->metrics(SM_CXPADDEDBORDER,dpi);
  if((app->options.flags&WINDOW_RESIZABLE)&&!api->zoomed(app->window)&&fy>=0&&fx>=0&&point.y>=0&&point.y<=fy){
   if(point.x<=0){*output=HTTOPLEFT;return 1;}
   RECT rect;if(!api->window_rect(app->window,&rect))break;
   *output=(int64_t)rect.right-rect.left-1-2*(int64_t)fx<=point.x ? HTTOPRIGHT : HTTOP;return 1;
  }
  uint32_t region=chrome_region(api,app,point);
  int movable=!(app->options.flags&WINDOW_NOT_MOVABLE);
  if(region==1&&movable){*output=HTCAPTION;return 1;}
  if(region==2){*output=(app->options.flags&WINDOW_MINIMIZABLE)?HTMINBUTTON:movable?HTCAPTION:HTNOWHERE;return 1;}
  if(region==3){*output=(app->options.flags&WINDOW_RESIZABLE)?HTMAXBUTTON:movable?HTCAPTION:HTNOWHERE;return 1;}
  if(region==4){*output=HTCLOSE;return 1;}
  if(chrome_current(api,app)&&point.x>=0&&point.y>=0&&(uint32_t)point.x<app->chrome_layout.width&&(uint32_t)point.y<app->chrome_layout.height){*output=HTCLIENT;return 1;}
  break;
 }
 case WM_NCMOUSEMOVE:{
  uint32_t hover=chrome_hit_kind(wp);if(app->chrome_hover!=hover){app->chrome_hover=hover;app->input.dirty=1;}
  TRACKMOUSEEVENT track={sizeof(track),TME_LEAVE|TME_NONCLIENT,app->window,HOVER_DEFAULT};(void)api->track(&track);break;
 }
 case WM_NCMOUSELEAVE:
  if(app->chrome_hover){app->chrome_hover=0;app->input.dirty=1;}break;
 case WM_NCLBUTTONDOWN:case WM_NCLBUTTONDBLCLK:
  if((wp==HTMINBUTTON||wp==HTMAXBUTTON||wp==HTCLOSE)&&chrome_current(api,app)){app->chrome_pressed=chrome_hit_kind(wp);app->input.dirty=1;*output=0;return 1;}break;
 case WM_NCLBUTTONUP:{
  (void)chrome_current(api,app);uint32_t pressed=app->chrome_pressed;app->chrome_pressed=0;
  if(pressed){app->input.dirty=1;
   if(pressed==chrome_hit_kind(wp))switch(pressed){
    case 2:if(app->options.flags&WINDOW_MINIMIZABLE)(void)api->show(app->window,SW_MINIMIZE);break;
    case 3:if(app->options.flags&WINDOW_RESIZABLE)(void)api->show(app->window,api->zoomed(app->window)?SW_RESTORE:SW_MAXIMIZE);break;
    case 4:(void)api->post(app->window,WM_CLOSE,0,0);break;
    default:break;
   }
   *output=0;return 1;
  }break;
 }
 case WM_LBUTTONUP:if(app->chrome_pressed){app->chrome_pressed=0;app->input.dirty=1;}break;
 default:break;
 }
 return 0;
}
static int frame_color_valid(uint32_t mode,uint32_t rgb,int border) {return mode<=2&&rgb<=0xffffff&&(mode==1||!rgb)&&(mode!=2||border);}
static int frame_valid(const WindowFrameAppearance* value) {
 if(!value||value->abi!=1)return 0;
 return value->dark<=1&&value->corners<=3&&frame_color_valid(value->border_mode,value->border_rgb,1)&&frame_color_valid(value->caption_mode,value->caption_rgb,0)&&frame_color_valid(value->text_mode,value->text_rgb,0);
}
static DWORD frame_color(uint32_t mode,uint32_t rgb) {return mode==0?0xffffffffU:mode==2?0xfffffffeU:RGB((rgb>>16)&255,(rgb>>8)&255,rgb&255);}
static int frame_set(const WindowChromeApi* api,NativeWindow* app,const WindowFrameAppearance* value,uint32_t* accepted) {
 if(!on_thread(app)||!app->window||app->closed||!accepted)return 0;
 if(!frame_valid(value))return -1;
 WindowFrameStatus staged={0};staged.abi=1;staged.configured=1;staged.requested=*value;
 HMODULE module=api->load(L"dwmapi.dll",NULL,LOAD_LIBRARY_SEARCH_SYSTEM32);
 if(module){
  FARPROC address=api->lookup(module,"DwmSetWindowAttribute");WindowDwmSet set=NULL;
  _Static_assert(sizeof(set)==sizeof(address),"DWM private function pointer");memcpy(&set,&address,sizeof(set));
  if(set){
   const DWORD attributes[5]={20,33,34,35,36};
   const DWORD values[5]={value->dark,value->corners,frame_color(value->border_mode,value->border_rgb),frame_color(value->caption_mode,value->caption_rgb),frame_color(value->text_mode,value->text_rgb)};
   for(uint32_t i=0;i<5;i++)if(SUCCEEDED(set(app->window,attributes[i],&values[i],sizeof(DWORD))))staged.accepted|=1U<<i;
  }
  (void)api->unload(module);
 }
 app->frame_appearance=staged;app->input.dirty=1;*accepted=staged.accepted;return 1;
}
#ifndef WINDOW_CHROME_NO_EXPORTS
static WindowChromeApi chrome_api(void){
 const WindowChromeApi api={GetClientRect,GetWindowRect,ScreenToClient,GetDpiForWindow,GetSystemMetricsForDpi,IsZoomed,DefWindowProcW,TrackMouseEvent,ShowWindow,PostMessageW,AdjustWindowRectExForDpi,LoadLibraryExW,GetProcAddress,FreeLibrary};return api;
}
static int adjust_client_rect(const WindowOptions* options,RECT* rect,DWORD style,DWORD ex,UINT dpi){WindowChromeApi api=chrome_api();return chrome_adjust_rect(&api,options,rect,style,ex,dpi);}
int platform_window_chrome_set(NativeWindow* app,const WindowChromeLayout* value){WindowChromeApi api=chrome_api();return chrome_set(&api,app,value);}
int platform_window_chrome_query(NativeWindow* app,WindowChromeStatus* output){WindowChromeApi api=chrome_api();return chrome_query(&api,app,output);}
int platform_window_frame_set(NativeWindow* app,const WindowFrameAppearance* value,uint32_t* accepted){WindowChromeApi api=chrome_api();return frame_set(&api,app,value,accepted);}
int platform_window_frame_query(NativeWindow* app,WindowFrameStatus* output){
 if(!on_thread(app)||!app->window||app->closed||!output)return 0;
 WindowFrameStatus result=app->frame_appearance;result.abi=1;result.requested.abi=1;*output=result;return 1;
}
uint32_t platform_window_chrome_fact(uint32_t index){
 static const uint32_t facts[]={1,sizeof(WindowChromeRegion),sizeof(WindowChromeLayout),sizeof(WindowChromeStatus),sizeof(WindowFrameAppearance),sizeof(WindowFrameStatus),offsetof(WindowChromeRegion,hit),offsetof(WindowChromeLayout,regions),offsetof(WindowFrameStatus,accepted),32};
 return index<sizeof(facts)/sizeof(facts[0])?facts[index]:UINT32_MAX;
}
#endif
