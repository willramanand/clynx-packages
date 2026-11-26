// Run the actual window procedure against the existing fake Win32 fixture.
#define main controls_legacy_main
#include "window_controls_packets.c"
#undef main
int main(void){
 require(controls_legacy_main()==0,100);created=destroyed=0;fake_active=NULL;memset(windows,0,sizeof(windows));
 WindowOptions opts=options();NativeWindow* app=platform_window_open_options(&opts);require(app!=NULL,101);HWND window=app->window;
 app->input.count=app->input.dirty=0;
 window_proc(window,WM_SETTINGCHANGE,0,(LPARAM)L"ImmersiveColorSetSuffix");require(!app->input.count&&!app->input.dirty,102);
 window_proc(window,WM_SETTINGCHANGE,0,(LPARAM)L"ImmersiveColorSet");require(app->input.count==1&&app->input.dirty&&app->input.events[0].kind==INPUT_PREFERENCES_CHANGED,103);
 window_proc(window,WM_THEMECHANGED,0,0);window_proc(window,WM_SYSCOLORCHANGE,0,0);window_proc(window,WM_DWMCOLORIZATIONCOLORCHANGED,0,0);
 require(app->input.count==1,104);
 // The actual poll establishes this sequence before dispatching WM_KEYDOWN.
 app->dispatch_key=7;window_proc(window,WM_KEYDOWN,VK_F5,0);app->dispatch_key=0;require(app->input.count==2&&app->input.events[1].key_ticket.sequence,105);uint64_t ticket=app->input.events[1].key_ticket.sequence;
 window_proc(window,WM_SETTINGCHANGE,SPI_SETCLIENTAREAANIMATION,0);require(app->input.count==3&&app->input.events[2].kind==INPUT_PREFERENCES_CHANGED&&app->input.events[1].key_ticket.sequence==ticket,106);
 require(platform_input_fact(0)==sizeof(InputEvent)&&platform_input_fact(1)==sizeof(Input)&&
  offsetof(InputEvent,scalar)==36&&offsetof(InputEvent,file_window)==2400&&offsetof(InputEvent,file_count)==2420&&offsetof(InputEvent,scroll)==2424,107);
 uint32_t last=0;for(uint32_t i=0;i<256;i++){uint32_t value=platform_input_fact(i);if(value==UINT32_MAX)break;last=value;}require(last==2,109);
 platform_window_close(app);require(created==destroyed&&!owned_windows,108);
 puts("Preferences actual adapter passed: exact theme marker, adjacent-only coalescing, preserved key/ticket barrier and T210 appended scroll ABI2 with preserved prefix; no native UI/settings writes");return 0;
}
