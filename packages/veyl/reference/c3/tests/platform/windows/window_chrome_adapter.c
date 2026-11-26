// Execute the real adapter with client chrome and existing fake window objects.
// The original fixture still runs first with unchanged default bindings.
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
static BOOL WINAPI chrome_client_rect(HWND,LPRECT);
static BOOL WINAPI chrome_client_screen(HWND,LPPOINT);
static int WINAPI fake_chrome_metric(int kind,UINT dpi){return (kind==SM_CXPADDEDBORDER?2:6)*(int)dpi/96;}
#define WINDOW_CONTROLS_CLIENT_RECT chrome_client_rect
#define WINDOW_CONTROLS_CLIENT_SCREEN chrome_client_screen
#define GetSystemMetricsForDpi fake_chrome_metric
#define main window_controls_legacy_main
#include "window_controls_packets.c"
#undef main
static int custom_top(FakeWindow* win){
 int frame=border(win->style)*(int)win->dpi/96;
 return win->app&&(win->app->options.flags&WINDOW_CLIENT_CHROME)&&!win->app->fullscreen ? (win->maximized?frame:0) : frame+caption(win->style)*(int)win->dpi/96;
}
static BOOL WINAPI chrome_client_rect(HWND handle,LPRECT output){
 FakeWindow* win=fake(handle);
 if(!(win->app->options.flags&WINDOW_CLIENT_CHROME))return client_rect(handle,output);
 int b=border(win->style)*(int)win->dpi/96;
 *output=(RECT){0,0,win->outer.right-win->outer.left-b*2,win->outer.bottom-win->outer.top-b-custom_top(win)};return TRUE;
}
static BOOL WINAPI chrome_client_screen(HWND handle,LPPOINT output){
 FakeWindow* win=fake(handle);
 if(!(win->app->options.flags&WINDOW_CLIENT_CHROME))return client_screen(handle,output);
 output->x+=win->outer.left+border(win->style)*(int)win->dpi/96;output->y+=win->outer.top+custom_top(win);return TRUE;
}
int main(void){
 require(window_controls_legacy_main()==0,60);created=destroyed=0;fake_active=NULL;memset(windows,0,sizeof(windows));
 WindowOptions opts=options();opts.flags&=~(uint32_t)(WINDOW_TITLEBAR|WINDOW_SHOW);opts.flags|=WINDOW_CLIENT_CHROME;
 opts.min_width=300;opts.min_height=200;creation_dpi=144;suppress_size=1;
 NativeWindow* app=platform_window_open_options(&opts);require(app!=NULL,61);HWND window=app->window;WindowState state;
 require(platform_window_state(app,&state)==1&&state.x==80&&state.y==90&&state.width==640&&state.height==480&&app->input.width==640&&app->input.height==480,62);
 // The shared fake leaves WINDOWPLACEMENT unchanged on SetWindowPos. Match the
 // real normal-window placement update before independently decoding restore.
 fake(window)->placement.rcNormalPosition=fake(window)->outer;require(platform_window_state(app,&state)==1,77);
 require(state.restore_x==80&&state.restore_y==90&&state.restore_width==640&&state.restore_height==480,63);
 suppress_size=0;require(platform_window_resize(app,800,500)==1&&platform_window_state(app,&state)==1&&state.width==800&&state.height==500&&app->input.height==500,64);
 MINMAXINFO minimum={0};window_proc(window,WM_GETMINMAXINFO,0,(LPARAM)&minimum);require(minimum.ptMinTrackSize.x==324&&minimum.ptMinTrackSize.y==212,65);
 WindowChromeLayout layout={0};layout.abi=1;layout.width=800;layout.height=500;layout.dpi=144;layout.count=1;layout.regions[0]=(WindowChromeRegion){0,0,800,40,1};
 require(platform_window_chrome_set(app,&layout)==1&&app->chrome_ready,66);
 fake(window)->maximized=1;require(platform_window_resize(app,700,400)==1&&platform_window_state(app,&state)==1&&state.width==700&&state.height==400&&!app->chrome_ready,67);fake(window)->maximized=0;
 require(platform_window_resize(app,600,360)==1,68);fake(window)->placement.rcNormalPosition=fake(window)->outer;
 RECT restored=fake(window)->outer;
 require(platform_window_command(app,WINDOW_FULLSCREEN)==1&&!app->fullscreen&&platform_window_state(app,&state)==1&&state.width==600&&state.height==360,78);
 require(platform_window_command(app,WINDOW_SHOW_COMMAND)==1&&platform_window_state(app,&state)==1&&state.width==1920&&state.height==1080,69);
 require(platform_window_command(app,WINDOW_RESTORE)==1&&!app->fullscreen&&!memcmp(&fake(window)->outer,&restored,sizeof(RECT))&&platform_window_state(app,&state)==1&&state.width==600&&state.height==360,70);
 for(UINT dpi=96;dpi<=192;dpi+=48){
  layout.width=state.width;layout.height=state.height;layout.dpi=state.dpi;require(platform_window_chrome_set(app,&layout)==1,71);fake(window)->dpi=dpi;
  RECT suggested={-100,50,800,650};suppress_size=1;window_proc(window,WM_DPICHANGED,MAKEWPARAM(dpi,dpi),(LPARAM)&suggested);
  require(!app->chrome_ready&&platform_window_state(app,&state)==1&&state.dpi==dpi&&state.width==app->input.width&&state.height==app->input.height,72);
 }
 WindowChromeStatus copied;require(platform_window_chrome_query(app,&copied)==1&&copied.mode==1&&!copied.ready,73);
 opts.flags|=WINDOW_TITLEBAR;require(!native_options_valid(&opts),74);opts.flags&=~(uint32_t)WINDOW_TITLEBAR;opts.kind=WINDOW_POPUP;require(!native_options_valid(&opts),75);
 platform_window_close(app);require(destroyed==created&&!owned_windows,76);
 puts("Window chrome actual fake-adapter checks passed: legacy regression, hidden144dpi exact client/restore extents, resize/max/min/fullscreenrestore, DPI stale-region invalidation and cleanup; no real window");return 0;
}
