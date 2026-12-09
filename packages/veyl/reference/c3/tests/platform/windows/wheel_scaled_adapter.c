// Actual owned-window adapter and source wheel codec; every settings/input
// query below is fake. No real window/user wheel/settings operation.
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <stddef.h>
static UINT wheel_chars=4,wheel_lines=3,spi_order[32];static unsigned spi_calls;static int fail_chars,fail_lines,shift_down,convert_fail;
static BOOL WINAPI wheel_spi(UINT action,UINT parameter,PVOID output,UINT flags){
 if(parameter||flags||!output||(action!=SPI_GETWHEELSCROLLCHARS&&action!=SPI_GETWHEELSCROLLLINES))abort();
 spi_order[spi_calls++%32]=action;if(action==SPI_GETWHEELSCROLLCHARS){*(UINT*)output=wheel_chars;return !fail_chars;}*(UINT*)output=wheel_lines;return !fail_lines;
}
static SHORT WINAPI wheel_key(int key){return key==VK_SHIFT&&shift_down?(SHORT)-32768:0;}
static BOOL WINAPI wheel_client(HWND window,LPPOINT point){(void)window;if(convert_fail)return FALSE;point->x+=10;point->y+=20;return TRUE;}
#define SystemParametersInfoW wheel_spi
#define GetKeyState wheel_key
#define ScreenToClient wheel_client
#define main legacy_controls_main
#include "window_controls_packets.c"
#undef main
int main(void){
 _Static_assert(sizeof(InputScroll)==24&&offsetof(InputEvent,scroll)==2424&&sizeof(InputEvent)==2448&&sizeof(Input)==379184,"T210 append-only scroll ABI2");
 _Static_assert(offsetof(InputEvent,scalar)==36&&offsetof(InputEvent,file_window)==2400&&offsetof(InputEvent,file_count)==2420,"Historical packet prefix unchanged");
 InputWheelSettings settings={0};fail_chars=fail_lines=1;input_wheel_settings_update(&settings,wheel_spi,0);require(!settings.chars&&!settings.lines&&spi_calls==2,140);
 fail_chars=fail_lines=0;spi_calls=0;input_wheel_settings_update(&settings,wheel_spi,0);require(settings.chars==4&&settings.lines==3&&spi_order[0]==SPI_GETWHEELSCROLLCHARS&&spi_order[1]==SPI_GETWHEELSCROLLLINES,141);
 wheel_chars=7;wheel_lines=5;fail_chars=1;input_wheel_settings_update(&settings,wheel_spi,SPI_GETWHEELSCROLLLINES);require(settings.chars==4&&settings.lines==5,142);
 unsigned before=spi_calls;input_wheel_settings_update(&settings,wheel_spi,SPI_SETWHEELSCROLLLINES);require(spi_calls==before,143);
 fail_chars=0;input_wheel_settings_update(&settings,wheel_spi,SPI_GETWHEELSCROLLCHARS);require(settings.chars==7&&settings.lines==5,144);
 const UINT messages[]={WM_MOUSEWHEEL,WM_MOUSEWHEEL,WM_MOUSEHWHEEL,WM_MOUSEHWHEEL};const short turns[]={120,60,120,-30};const uint32_t modifiers[]={0,INPUT_SHIFT,0,INPUT_SHIFT};const float dx[]={0,3.5f,-7,1.75f},dy[]={5,0,0,0};
 for(unsigned i=0;i<4;i++){
  InputEvent event={0};require(input_wheel_event_scaled(&settings,wheel_client,NULL,messages[i],MAKEWPARAM(0,(WORD)turns[i]),MAKELPARAM(-5,-10),modifiers[i],&event),145);
  require(event.x==5&&event.y==10&&event.delta==(float)turns[i]/120&&event.scroll.x==dx[i]&&event.scroll.y==dy[i]&&event.scroll.enabled==1&&event.scroll.touch_phase==INPUT_TOUCH_MOVED&&event.scroll.source==INPUT_SCROLL_POINTER&&event.scroll.unit==INPUT_SCROLL_LINES,146);
 }
 settings.lines=UINT32_MAX;InputEvent event={0};require(input_wheel_event_scaled(&settings,wheel_client,NULL,WM_MOUSEWHEEL,MAKEWPARAM(0,120),0,0,&event)&&event.scroll.y==(float)UINT32_MAX,147);
 InputEvent saved=event;convert_fail=1;require(!input_wheel_event_scaled(&settings,wheel_client,NULL,WM_MOUSEWHEEL,0,0,0,&event)&&!memcmp(&saved,&event,sizeof(event)),148);convert_fail=0;
 require(legacy_controls_main()==0,149);created=destroyed=0;fake_active=NULL;memset(windows,0,sizeof(windows));
 wheel_chars=4;wheel_lines=3;spi_calls=0;WindowOptions opts=options();NativeWindow* app=platform_window_open_options(&opts);require(app&&app->wheel.chars==4&&app->wheel.lines==3&&spi_calls==2,150);HWND window=app->window;app->input.count=app->input.dirty=0;
 window_proc(window,WM_MOUSEWHEEL,MAKEWPARAM(0,60),MAKELPARAM(-5,-10));require(app->input.count==1&&app->input.events[0].scroll.y==1.5f&&app->input.events[0].delta==0.5f,151);
 shift_down=1;window_proc(window,WM_MOUSEWHEEL,MAKEWPARAM(MK_SHIFT,120),0);require(app->input.count==2&&app->input.events[1].kind==INPUT_WHEEL&&app->input.events[1].scroll.x==4&&app->input.events[1].scroll.y==0&&app->input.events[1].delta==1,152);
 window_proc(window,WM_MOUSEHWHEEL,MAKEWPARAM(MK_SHIFT,120),0);require(app->input.count==3&&app->input.events[2].kind==INPUT_WHEEL_HORIZONTAL&&app->input.events[2].scroll.x==-4&&app->input.events[2].delta==1,153);shift_down=0;
 before=spi_calls;window_proc(window,WM_SETTINGCHANGE,0,(LPARAM)L"ImmersiveColorSet");require(spi_calls==before,154);
 wheel_chars=2;wheel_lines=0;fail_lines=1;window_proc(window,WM_SETTINGCHANGE,SPI_GETWHEELSCROLLLINES,0);require(app->wheel.chars==2&&app->wheel.lines==3&&spi_calls==before+2,155);
 before=spi_calls;window_proc(window,WM_SETTINGCHANGE,SPI_SETWHEELSCROLLCHARS,0);require(spi_calls==before,156);
 fail_lines=0;window_proc(window,WM_SETTINGCHANGE,SPI_GETWHEELSCROLLCHARS,0);require(!app->wheel.lines,157);
 unsigned count=app->input.count;window_proc(window,WM_MOUSEWHEEL,MAKEWPARAM(0,120),0);require(app->input.count==count+1&&!app->input.events[count].scroll.y&&app->input.events[count].scroll.enabled,158);
 // Preserve ordinary adjacent wheel/key ordering; helper coalescing never
 // becomes an implicit native queue reordering or event merge.
 app->input.count=0;window_proc(window,WM_MOUSEWHEEL,MAKEWPARAM(0,120),0);InputEvent key={0};key.kind=INPUT_KEY_UP;key.key=INPUT_KEY_A;enqueue(app,key);window_proc(window,WM_MOUSEHWHEEL,MAKEWPARAM(0,120),0);require(app->input.count==3&&app->input.events[0].kind==INPUT_WHEEL&&app->input.events[1].kind==INPUT_KEY_UP&&app->input.events[2].kind==INPUT_WHEEL_HORIZONTAL,159);
 platform_window_close(app);require(created==destroyed&&!owned_windows,160);
 puts("Source wheel actual fake-adapter PASS: chars/lines zero/init/independent failure/GET notifications, fractional+Shift+HWHEEL signs, literalUINT_MAX, appended ABI2/prefix, ordered queue and cleanup; no user input/settings");return 0;
}