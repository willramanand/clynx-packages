/* Execute real creation/export glue with fake OS windows and composition APIs. */
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
struct WindowBackgroundApi;
static struct WindowBackgroundApi fake_background_api(void);
#define WINDOW_BACKGROUND_API fake_background_api
#define main window_controls_legacy_main
#include "window_controls_packets.c"
#undef main
static unsigned background_loads,background_unloads,background_calls;
static BOOL fake_build(DWORD* output){*output=22621;return TRUE;}
static HMODULE WINAPI fake_load(LPCWSTR name,HANDLE file,DWORD flags){(void)name;(void)file;require(flags==LOAD_LIBRARY_SEARCH_SYSTEM32,70);background_loads++;return (HMODULE)(uintptr_t)1;}
static BOOL WINAPI fake_unload(HMODULE module){(void)module;background_unloads++;return TRUE;}
static BOOL WINAPI fake_accent(HWND window,WindowCompositionData* data){
 require(fake(window)->alive&&data->attribute==19&&data->size==16,71);WindowAccentPolicy* accent=data->data;require(accent->state==4&&accent->color==0x01000000U,72);background_calls++;return TRUE;
}
static FARPROC WINAPI fake_lookup(HMODULE module,LPCSTR name){
 (void)module;require(!strcmp(name,"SetWindowCompositionAttribute"),73);FARPROC address=NULL;WindowCompositionSet fn=fake_accent;memcpy(&address,&fn,sizeof(address));return address;
}
static WindowBackgroundApi fake_background_api(void){const WindowBackgroundApi api={fake_build,fake_load,fake_lookup,fake_unload};return api;}
int main(void){
 int result=window_controls_legacy_main();if(result)return result;
 WindowOptions value=options();value.flags&=~(uint32_t)WINDOW_SHOW;value.flags|=2U<<9;
 NativeWindow* app=platform_window_open_options(&value);require(app&&background_calls==1&&background_loads==1&&background_unloads==1,74);
 WindowBackgroundStatus status={0};require(platform_window_background_query(app,&status)==1&&status.abi==1&&status.configured&&status.requested==2&&status.available&&status.accepted,75);
 require(platform_window_background_fact(0)==1&&platform_window_background_fact(1)==20&&platform_window_background_fact(2)==8&&platform_window_background_fact(3)==16&&platform_window_background_fact(4)==4,76);
 platform_window_close(app);require(created==destroyed,77);
 puts("Windows background actual fake adapter passed: option bits, hidden creation, source accent payload, exported query/facts and scoped DLL/window cleanup; no OS composition");return 0;
}
