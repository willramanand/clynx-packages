/* SDK-typed fake requests only: no real window, DLL, version or compositor call. */
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <dwmapi.h>
#include <stdint.h>
#include <stddef.h>
#include <string.h>
#include <stdio.h>
#include <stdlib.h>
typedef struct NativeWindow NativeWindow;
#include "../../../src/platform/windows/native/window_controls.h"
struct NativeWindow {HWND window;DWORD thread;int closed;struct {int dirty;} input;WindowBackgroundStatus background;};
static int on_thread(NativeWindow* app){return app&&app->thread==7;}
#define WINDOW_BACKGROUND_NO_EXPORTS
#include "../../../src/platform/windows/native/window_background.h"
static DWORD build_number=22621;static int fail_version,fail_load,fail_lookup,fail_call;
static unsigned loads,unloads,calls,versions;static int dwm;
static WindowAccentPolicy policy;static DWORD attribute,backdrop;
static void check(int value,int code){if(!value){fprintf(stderr,"BACKGROUND SDK/FAKE FAILED: %d\n",code);exit(code);}}
static BOOL build(DWORD* output){versions++;if(fail_version)return FALSE;*output=build_number;return TRUE;}
static HMODULE WINAPI load(LPCWSTR name,HANDLE file,DWORD flags){
 check(!file&&flags==LOAD_LIBRARY_SEARCH_SYSTEM32,1);loads++;dwm=!wcscmp(name,L"dwmapi.dll");check(dwm||!wcscmp(name,L"user32.dll"),2);return fail_load?NULL:(HMODULE)(uintptr_t)1;
}
static BOOL WINAPI unload(HMODULE module){check(module==(HMODULE)(uintptr_t)1,3);unloads++;return TRUE;}
static BOOL WINAPI accent(HWND window,WindowCompositionData* data){
 check(window==(HWND)(uintptr_t)1&&data->attribute==19&&data->size==sizeof(policy),4);policy=*(WindowAccentPolicy*)data->data;calls++;return !fail_call;
}
static HRESULT WINAPI mica(HWND window,DWORD attr,LPCVOID value,DWORD size){
 check(window==(HWND)(uintptr_t)1&&size==sizeof(DWORD),5);attribute=attr;backdrop=*(const DWORD*)value;calls++;return fail_call?E_FAIL:S_OK;
}
static FARPROC WINAPI lookup(HMODULE module,LPCSTR name){
 (void)module;if(fail_lookup)return NULL;FARPROC result=NULL;
 if(dwm){check(!strcmp(name,"DwmSetWindowAttribute"),6);WindowBackgroundDwmSet fn=mica;memcpy(&result,&fn,sizeof(result));}
 else {check(!strcmp(name,"SetWindowCompositionAttribute"),7);WindowCompositionSet fn=accent;memcpy(&result,&fn,sizeof(result));}return result;
}
static const WindowBackgroundApi api={build,load,lookup,unload};
_Static_assert(sizeof(WindowBackgroundStatus)==20&&offsetof(WindowBackgroundStatus,accepted)==16,"copied status packet");
_Static_assert(sizeof(WindowAccentPolicy)==16&&sizeof(WindowCompositionData)==24&&offsetof(WindowCompositionData,data)==8,"accent private ABI");
_Static_assert(DWMWA_SYSTEMBACKDROP_TYPE==38&&DWMSBT_MAINWINDOW==2&&DWMSBT_TABBEDWINDOW==4,"DWM SDK facts");
int main(void){
 NativeWindow app={0};app.window=(HWND)(uintptr_t)1;app.thread=7;WindowBackgroundStatus status={0};
 check(background_query(&app,&status)==1&&status.abi==1&&!status.configured&&!status.accepted,10);
 for(uint32_t mode=0;mode<5;mode++){
  check(background_set(&api,&app,mode,&status)==1&&status.configured&&status.requested==mode&&status.available&&status.accepted,11);
  if(mode<3)check(policy.state==(mode==0?0U:mode==1?2U:4U)&&policy.flags==(mode==2?0U:2U)&&policy.color==(mode==2?0x01000000U:0U)&&!policy.animation,12);
  else check(attribute==38&&backdrop==(mode==3?2U:4U),13);
 }
 check(loads==5&&unloads==5&&calls==5&&app.input.dirty,14);
 unsigned previous=calls;build_number=17762;check(background_set(&api,&app,2,&status)==1&&!status.available&&!status.accepted&&calls==previous,15);
 build_number=17763;check(background_set(&api,&app,2,&status)==1&&status.accepted,16);
 build_number=22620;previous=calls;check(background_set(&api,&app,3,&status)==1&&!status.available&&calls==previous,17);build_number=22621;
 fail_call=1;check(background_set(&api,&app,4,&status)==1&&status.available&&!status.accepted&&app.background.requested==4,18);fail_call=0;
 fail_lookup=1;unsigned count=unloads;check(background_set(&api,&app,0,&status)==1&&!status.available&&unloads==count+1,19);fail_lookup=0;
 fail_load=1;count=unloads;check(background_set(&api,&app,0,&status)==1&&!status.available&&unloads==count,20);fail_load=0;
 fail_version=1;count=loads;check(background_set(&api,&app,0,&status)==1&&!status.available&&loads==count,21);fail_version=0;
 status.abi=777;count=versions;check(background_set(&api,&app,5,&status)==-1&&status.abi==777&&versions==count,22);
 app.closed=1;check(!background_set(&api,&app,1,&status)&&!background_query(&app,&status)&&status.abi==777,23);app.closed=0;app.thread=8;
 check(!background_set(&api,&app,1,&status)&&!background_query(&app,&status),24);
 puts("Windows background SDK/fake checks passed: five source requests, build gates, exact accent/DWM values, availability versus acceptance, DLL cleanup and atomic invalid/lifetime guards; no compositor");return 0;
}
