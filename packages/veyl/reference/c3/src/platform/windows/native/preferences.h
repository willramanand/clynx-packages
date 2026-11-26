// Read-only UISettings source theme +SDK contrast/motion. No retained COM
// subscriptions, registry access, settings writes or global apartment policy.
#pragma once
#include <windows.h>
#include <roapi.h>
#include <windows.ui.viewmanagement.h>
#include <stdint.h>
#include <wchar.h>
typedef __x_ABI_CWindows_CUI_CViewManagement_CIUISettings3 PreferencesSettings;
typedef struct {uint32_t abi,appearance,flags;uint32_t foreground,background,accent,contrast_foreground,contrast_background,highlight,highlight_text,disabled_text;} PreferencesPacket;
typedef struct {
 HRESULT (WINAPI *apartment)(APTTYPE*,APTTYPEQUALIFIER*);
 HRESULT (WINAPI *initialize)(RO_INIT_TYPE);void (WINAPI *uninitialize)(void);
 HRESULT (WINAPI *string)(PCNZWCH,UINT32,HSTRING*);HRESULT (WINAPI *delete_string)(HSTRING);
 HRESULT (WINAPI *activate)(HSTRING,IInspectable**);
 BOOL (WINAPI *parameters)(UINT,UINT,PVOID,UINT);DWORD (WINAPI *color)(int);
} PreferencesApi;
static const GUID preferences_settings_iid={0x03021be4,0x5254,0x4781,{0x81,0x94,0x51,0x68,0xf7,0xd0,0x6d,0x7b}};
static uint32_t preferences_rgb(struct __x_ABI_CWindows_CUI_CColor color){return ((uint32_t)color.R<<16)|((uint32_t)color.G<<8)|color.B;}
static uint32_t preferences_system_rgb(DWORD color){return ((uint32_t)GetRValue(color)<<16)|((uint32_t)GetGValue(color)<<8)|GetBValue(color);}
static uint32_t preferences_dark(struct __x_ABI_CWindows_CUI_CColor color){return 5U*color.G+2U*color.R+color.B>8U*128U;}
//1success,0bad packet,-1read failure,-2apartment,-3unavailable,-4reentry.
// OS settings may change between getter calls; only caller publication is atomic.
static int preferences_read(const PreferencesApi* api,uint32_t abi,PreferencesPacket* output,int* busy){
 if(abi!=1||!output||!busy)return 0;if(*busy)return -4;*busy=1;
 int result=-1,owned=0;HSTRING name=NULL;IInspectable* instance=NULL;PreferencesSettings* settings=NULL;PreferencesPacket staged={0};
 APTTYPE apartment;APTTYPEQUALIFIER qualifier;RO_INIT_TYPE init=RO_INIT_SINGLETHREADED;
 HRESULT status=api->apartment(&apartment,&qualifier);
 if(status!=CO_E_NOTINITIALIZED){
  if(FAILED(status))goto done;
  if(apartment==APTTYPE_MTA)init=RO_INIT_MULTITHREADED;
  else if(apartment!=APTTYPE_STA&&apartment!=APTTYPE_MAINSTA){result=-2;goto done;}
 }
 status=api->initialize(init);if(FAILED(status)){result=status==RPC_E_CHANGED_MODE?-2:-1;goto done;}owned=1;
 status=api->string(RuntimeClass_Windows_UI_ViewManagement_UISettings,(UINT32)wcslen(RuntimeClass_Windows_UI_ViewManagement_UISettings),&name);if(FAILED(status)||!name)goto done;
 status=api->activate(name,&instance);if(FAILED(status)||!instance){if(status==REGDB_E_CLASSNOTREG)result=-3;goto done;}
 status=instance->lpVtbl->QueryInterface(instance,&preferences_settings_iid,(void**)&settings);if(FAILED(status)||!settings)goto done;
 struct __x_ABI_CWindows_CUI_CColor foreground={0},background={0},accent={0};
 if(FAILED(settings->lpVtbl->GetColorValue(settings,UIColorType_Foreground,&foreground))||FAILED(settings->lpVtbl->GetColorValue(settings,UIColorType_Background,&background))||FAILED(settings->lpVtbl->GetColorValue(settings,UIColorType_Accent,&accent)))goto done;
 HIGHCONTRASTW contrast={sizeof(HIGHCONTRASTW),0,NULL};BOOL animation=FALSE;
 if(!api->parameters(SPI_GETHIGHCONTRAST,sizeof(contrast),&contrast,0)||!api->parameters(SPI_GETCLIENTAREAANIMATION,0,&animation,0))goto done;
 staged=(PreferencesPacket){1,preferences_dark(foreground),(contrast.dwFlags&HCF_HIGHCONTRASTON?1U:0U)|(!animation?2U:0U),
  preferences_rgb(foreground),preferences_rgb(background),preferences_rgb(accent),preferences_system_rgb(api->color(COLOR_WINDOWTEXT)),preferences_system_rgb(api->color(COLOR_WINDOW)),
  preferences_system_rgb(api->color(COLOR_HIGHLIGHT)),preferences_system_rgb(api->color(COLOR_HIGHLIGHTTEXT)),preferences_system_rgb(api->color(COLOR_GRAYTEXT))};
 // Cleanup, including external Release methods, finishes before publication.
 result=1;
done:
 if(settings)settings->lpVtbl->Release(settings);
 if(instance)instance->lpVtbl->Release(instance);
 if(name)(void)api->delete_string(name);
 if(owned)api->uninitialize();
 if(result==1)*output=staged;*busy=0;return result;
}
