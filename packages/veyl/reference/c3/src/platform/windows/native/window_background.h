/* Selected GPUI Windows background requests, Zed f0d896f2, Apache-2.0.
 * Version gates/accent packets match window.rs. Scoped DLL pins and copied
 * acceptance status are original; no borrowed OS ABI enters public C3. */
#pragma once
#include <winternl.h>
typedef struct {uint32_t state,flags,color,animation;} WindowAccentPolicy;
typedef struct {uint32_t attribute;void* data;SIZE_T size;} WindowCompositionData;
typedef BOOL (WINAPI *WindowCompositionSet)(HWND,WindowCompositionData*);
typedef HRESULT (WINAPI *WindowBackgroundDwmSet)(HWND,DWORD,LPCVOID,DWORD);
typedef LONG (WINAPI *WindowRtlVersion)(PRTL_OSVERSIONINFOW);
typedef struct WindowBackgroundApi {
 BOOL (*build)(DWORD*);
 HMODULE (WINAPI *load)(LPCWSTR,HANDLE,DWORD);
 FARPROC (WINAPI *lookup)(HMODULE,LPCSTR);
 BOOL (WINAPI *unload)(HMODULE);
} WindowBackgroundApi;
static int background_set(const WindowBackgroundApi* api,NativeWindow* app,uint32_t mode,WindowBackgroundStatus* output) {
 if(!on_thread(app)||!app->window||app->closed||!output)return 0;
 if(mode>4)return -1;
 WindowBackgroundStatus staged={1,1,mode,0,0};DWORD build=0;
 if(api->build(&build)&&build>=(mode>=3?22621U:17763U)){
  HMODULE library=api->load(mode>=3?L"dwmapi.dll":L"user32.dll",NULL,LOAD_LIBRARY_SEARCH_SYSTEM32);
  if(library){
   FARPROC address=api->lookup(library,mode>=3?"DwmSetWindowAttribute":"SetWindowCompositionAttribute");
   if(address){
    staged.available=1;
    if(mode>=3){
     WindowBackgroundDwmSet set=NULL;_Static_assert(sizeof(set)==sizeof(address),"background DWM pointer");memcpy(&set,&address,sizeof(set));
     DWORD value=mode==3?2:4;staged.accepted=SUCCEEDED(set(app->window,38,&value,sizeof(value)));
    }else{
     WindowCompositionSet set=NULL;_Static_assert(sizeof(set)==sizeof(address),"background accent pointer");memcpy(&set,&address,sizeof(set));
     WindowAccentPolicy accent={mode==0?0:mode==1?2:4,mode==2?0:2,mode==2?0x01000000U:0,0};
     WindowCompositionData data={19,&accent,sizeof(accent)};staged.accepted=set(app->window,&data)!=FALSE;
    }
   }
   (void)api->unload(library);
  }
 }
 app->background=staged;app->input.dirty=1;*output=staged;return 1;
}
static int background_query(NativeWindow* app,WindowBackgroundStatus* output) {
 if(!on_thread(app)||!app->window||app->closed||!output)return 0;
 WindowBackgroundStatus staged=app->background;staged.abi=1;*output=staged;return 1;
}
#ifndef WINDOW_BACKGROUND_NO_EXPORTS
#ifndef WINDOW_BACKGROUND_API
static BOOL background_build(DWORD* output) {
 HMODULE library=LoadLibraryExW(L"ntdll.dll",NULL,LOAD_LIBRARY_SEARCH_SYSTEM32);if(!library)return FALSE;
 FARPROC address=GetProcAddress(library,"RtlGetVersion");WindowRtlVersion version=NULL;
 _Static_assert(sizeof(version)==sizeof(address),"background version pointer");memcpy(&version,&address,sizeof(version));
 RTL_OSVERSIONINFOW value={0};value.dwOSVersionInfoSize=sizeof(value);
 BOOL success=version&&version(&value)>=0;if(success)*output=value.dwBuildNumber;(void)FreeLibrary(library);return success;
}
static WindowBackgroundApi background_api(void){const WindowBackgroundApi api={background_build,LoadLibraryExW,GetProcAddress,FreeLibrary};return api;}
#define WINDOW_BACKGROUND_API background_api
#endif
int platform_window_background_set(NativeWindow* app,uint32_t mode,WindowBackgroundStatus* output){WindowBackgroundApi api=WINDOW_BACKGROUND_API();return background_set(&api,app,mode,output);}
int platform_window_background_query(NativeWindow* app,WindowBackgroundStatus* output){return background_query(app,output);}
uint32_t platform_window_background_fact(uint32_t index){
 static const uint32_t facts[]={1,sizeof(WindowBackgroundStatus),offsetof(WindowBackgroundStatus,requested),offsetof(WindowBackgroundStatus,accepted),4};
 return index<sizeof(facts)/sizeof(facts[0])?facts[index]:UINT32_MAX;
}
#endif
