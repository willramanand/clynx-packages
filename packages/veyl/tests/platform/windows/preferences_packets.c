// SDK UISettings/COM/SPI boundary with fake read-only services only. No settings
// writes, project window, subscription, message broadcast or live theme change.
#define WIN32_LEAN_AND_MEAN
#include <stdio.h>
#include <stdlib.h>
#include "../../../src/platform/windows/native/preferences.h"
#include "../../../src/platform/windows/native/window_preferences.h"
static unsigned inits,dones,strings,deletes,objects,colors,parameters,system_colors;
static LONG instance_refs,settings_refs;static int live_string,busy,fail,nested;
static APTTYPE apartment=APTTYPE_STA;static HRESULT apartment_result=S_OK,initialize_result=S_OK;
static RO_INIT_TYPE last_init;static struct __x_ABI_CWindows_CUI_CColor fore={255,128,128,128};
static PreferencesApi* current_api;static PreferencesPacket* current_output;
static IInspectable instance;static PreferencesSettings settings;
static void check(int value,int code){if(!value){fprintf(stderr,"PREFERENCES SDK failed%d\n",code);exit(code);}}
static HRESULT WINAPI apt(APTTYPE* type,APTTYPEQUALIFIER* qualifier){*type=apartment;*qualifier=APTTYPEQUALIFIER_NONE;return apartment_result;}
static HRESULT WINAPI initialize(RO_INIT_TYPE value){inits++;last_init=value;return initialize_result;}
static void WINAPI uninitialize(void){check(!instance_refs&&!settings_refs&&!live_string,1);check(current_output->foreground==777,2);dones++;}
static HRESULT WINAPI string_create(PCNZWCH value,UINT32 length,HSTRING* output){check(length==wcslen(RuntimeClass_Windows_UI_ViewManagement_UISettings)&&!wmemcmp(value,RuntimeClass_Windows_UI_ViewManagement_UISettings,length),3);strings++;live_string=1;*output=(HSTRING)(uintptr_t)1;return fail==2?E_FAIL:S_OK;}
static HRESULT WINAPI string_delete(HSTRING value){check(value==(HSTRING)(uintptr_t)1&&live_string,4);live_string=0;deletes++;return S_OK;}
static ULONG STDMETHODCALLTYPE instance_addref(IInspectable* self){check(self==&instance,5);return (ULONG)++instance_refs;}
static ULONG STDMETHODCALLTYPE instance_release(IInspectable* self){check(self==&instance&&instance_refs>0,6);return (ULONG)--instance_refs;}
static HRESULT STDMETHODCALLTYPE query(IInspectable* self,REFIID iid,void** output){check(self==&instance&&IsEqualIID(iid,&preferences_settings_iid),7);settings_refs++;*output=&settings;return fail==4?E_NOINTERFACE:S_OK;}
static ULONG STDMETHODCALLTYPE settings_addref(PreferencesSettings* self){check(self==&settings,8);return (ULONG)++settings_refs;}
static ULONG STDMETHODCALLTYPE settings_release(PreferencesSettings* self){check(self==&settings&&settings_refs>0,9);if(nested){PreferencesPacket sentinel={.foreground=777};check(preferences_read(current_api,1,&sentinel,&busy)==-4&&sentinel.foreground==777,10);}return (ULONG)--settings_refs;}
static HRESULT STDMETHODCALLTYPE color(PreferencesSettings* self,enum __x_ABI_CWindows_CUI_CViewManagement_CUIColorType kind,struct __x_ABI_CWindows_CUI_CColor* output){
 check(self==&settings,11);colors++;
 if(kind==UIColorType_Foreground)*output=fore;
 else if(kind==UIColorType_Background)*output=(struct __x_ABI_CWindows_CUI_CColor){255,1,2,3};
 else {check(kind==UIColorType_Accent,12);*output=(struct __x_ABI_CWindows_CUI_CColor){255,4,5,6};}
 return fail==5&&kind==UIColorType_Accent?E_FAIL:S_OK;
}
static IInspectableVtbl instance_table={query,instance_addref,instance_release,NULL,NULL,NULL};
static __x_ABI_CWindows_CUI_CViewManagement_CIUISettings3Vtbl settings_table={NULL,settings_addref,settings_release,NULL,NULL,NULL,color,NULL,NULL};
static HRESULT WINAPI activate(HSTRING name,IInspectable** output){
 check(name==(HSTRING)(uintptr_t)1&&live_string,13);instance_refs++;objects++;*output=&instance;
 if(nested){PreferencesPacket sentinel={.foreground=777};check(preferences_read(current_api,1,&sentinel,&busy)==-4&&sentinel.foreground==777,14);}
 return fail==3?E_FAIL:S_OK;
}
static BOOL WINAPI parameters_read(UINT action,UINT length,PVOID output,UINT flags){
 check(!flags,15);parameters++;
 if(action==SPI_GETHIGHCONTRAST){HIGHCONTRASTW* value=output;check(length==sizeof(*value)&&value->cbSize==sizeof(*value),16);value->dwFlags=HCF_HIGHCONTRASTON|HCF_AVAILABLE;return TRUE;}
 check(action==SPI_GETCLIENTAREAANIMATION&&!length,17);*(BOOL*)output=FALSE;return fail==6?FALSE:TRUE;
}
static DWORD WINAPI system_color(int kind){check(kind==COLOR_WINDOWTEXT||kind==COLOR_WINDOW||kind==COLOR_HIGHLIGHT||kind==COLOR_HIGHLIGHTTEXT||kind==COLOR_GRAYTEXT,18);system_colors++;return RGB(kind,kind+1,kind+2);}
static void reset(void){check(!instance_refs&&!settings_refs&&!live_string&&!busy,19);inits=dones=strings=deletes=objects=colors=parameters=system_colors=0;fail=nested=0;apartment=APTTYPE_STA;apartment_result=S_OK;initialize_result=S_OK;}
int main(void){
 instance.lpVtbl=&instance_table;settings.lpVtbl=&settings_table;PreferencesApi api={apt,initialize,uninitialize,string_create,string_delete,activate,parameters_read,system_color};current_api=&api;
 PreferencesPacket output={.foreground=777};current_output=&output;
 check(preferences_read(&api,2,&output,&busy)==0&&output.foreground==777&&!inits,20);
 check(preferences_read(&api,1,&output,&busy)==1&&output.abi==1&&output.appearance==0&&output.flags==3&&output.foreground==0x808080&&output.background==0x010203&&output.accent==0x040506&&output.contrast_foreground==0x08090a&&inits==1&&dones==1&&strings==deletes&&system_colors==5,21);
 reset();output.foreground=777;fore.B=129;fore.A=0;apartment=APTTYPE_MTA;initialize_result=S_FALSE;
 check(preferences_read(&api,1,&output,&busy)==1&&output.appearance==1&&last_init==RO_INIT_MULTITHREADED&&dones==1,22);
 reset();output.foreground=777;apartment_result=CO_E_NOTINITIALIZED;
 check(preferences_read(&api,1,&output,&busy)==1&&last_init==RO_INIT_SINGLETHREADED&&dones==1,23);
 reset();output.foreground=777;apartment=APTTYPE_NA;
 check(preferences_read(&api,1,&output,&busy)==-2&&!inits&&!dones&&output.foreground==777,24);
 reset();output.foreground=777;initialize_result=RPC_E_CHANGED_MODE;
 check(preferences_read(&api,1,&output,&busy)==-2&&inits==1&&!dones&&output.foreground==777,25);
 for(int mode=2;mode<=6;mode++){
  reset();output.foreground=777;fail=mode;
  check(preferences_read(&api,1,&output,&busy)==-1&&output.foreground==777&&inits==1&&dones==1&&strings==deletes&&!busy,26+mode);
 }
 reset();output.foreground=777;nested=1;
 check(preferences_read(&api,1,&output,&busy)==1&&inits==1&&dones==1&&!busy,33);
 check(window_preferences_message(WM_SETTINGCHANGE,0,(LPARAM)L"ImmersiveColorSet")&& !window_preferences_message(WM_SETTINGCHANGE,0,(LPARAM)L"ImmersiveColorSetExtra")&&!window_preferences_message(WM_SETTINGCHANGE,0,0),34);
 check(window_preferences_message(WM_SETTINGCHANGE,SPI_SETCLIENTAREAANIMATION,0)&&window_preferences_message(WM_THEMECHANGED,0,0)&&window_preferences_message(WM_SYSCOLORCHANGE,0,0)&&!window_preferences_message(WM_MOUSEMOVE,0,0),35);
 puts("Preferences SDK fake passed: exact source classifier/colors, read-only contrast/motion, STA/MTA/scoped ownership, partial-output atomicity, cleanup-before-publication, nested guards and native marker recognition; no settings writes");return 0;
}
