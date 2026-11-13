// App facade natives adapt pinned GPUI Windows platform.rs restart,
// set_app_identity, prevent_idle_sleep, should_auto_hide_scrollbars and
// has_package_identity, keyboard.rs WindowsKeyboardLayout, window.rs
// play_system_bell, destination_list.rs and system_notifications.rs
// (f0d896f2c18a543335eb155f729d36b624695591), Zed Industries, Apache-2.0.
// Bounded C packets are thin: C3 validates and builds every string first.
#pragma once
#include <shobjidl.h>
#include <propsys.h>
#include <roapi.h>
#include <winstring.h>
#include <appmodel.h>
#include <windows.ui.notifications.h>
#include <windows.data.xml.dom.h>
#include <windows.ui.viewmanagement.h>
#include <stdint.h>
#include <string.h>
#include <wchar.h>
#pragma comment(lib,"advapi32.lib")
#pragma comment(lib,"shell32.lib")
#pragma comment(lib,"ole32.lib")
#pragma comment(lib,"runtimeobject.lib")
#pragma comment(lib,"user32.lib")

#define FACADE_KEYBOARD_ID_UNITS 16u
#define FACADE_KEYBOARD_NAME_UNITS 256u
#define FACADE_TOAST_RESPONSE_UNITS 512u
#define FACADE_TOAST_QUEUE_LIMIT 32u
#define FACADE_JUMP_REMOVED_LIMIT 16u
#define FACADE_JUMP_DESCRIPTION_UNITS 1024u
#define FACADE_TEXT_UNITS 32767u

typedef struct { uint16_t id[FACADE_KEYBOARD_ID_UNITS]; uint32_t id_length; uint16_t name[FACADE_KEYBOARD_NAME_UNITS]; uint32_t name_length; } KeyboardLayoutPacket;
typedef struct { char tag[16]; uint32_t length, truncated; uint16_t units[FACADE_TOAST_RESPONSE_UNITS]; } ToastResponsePacket;
typedef struct { const char* arguments; uint32_t arguments_length; const char* description; uint32_t description_length; const char* title; uint32_t title_length; uint32_t folder_icon; } JumpLinkPacket;
typedef struct { uint32_t count, overflow; uint32_t lengths[FACADE_JUMP_REMOVED_LIMIT]; uint16_t units[FACADE_JUMP_REMOVED_LIMIT][FACADE_JUMP_DESCRIPTION_UNITS]; } JumpRemovedPacket;

static const GUID facade_ui_settings5_iid={0x5349d588,0x0cb5,0x5f05,{0xbd,0x34,0x70,0x6b,0x32,0x31,0xf0,0xbd}};
static const GUID facade_toast_statics_iid={0x50ac103f,0xd235,0x4598,{0xbb,0xef,0x98,0xfe,0x4d,0x1a,0x3a,0xd4}};
static const GUID facade_toast_factory_iid={0x04124b20,0x82c6,0x4229,{0xb1,0x09,0xfd,0x9e,0xd4,0x66,0x2b,0x53}};
static const GUID facade_toast2_iid={0x9dfb9fd1,0x143a,0x490e,{0x90,0xbf,0xb9,0xfb,0xa7,0x13,0x2d,0xe7}};
static const GUID facade_toast_activated_iid={0xe3bf92f3,0xc197,0x436f,{0x82,0x65,0x06,0x25,0x82,0x4f,0x8d,0xac}};
static const GUID facade_toast_handler_iid={0xab54de2d,0x97d9,0x5528,{0xb6,0xad,0x10,0x5a,0xfe,0x15,0x65,0x30}};
static const GUID facade_xml_document_iid={0xf7f3a506,0x1e87,0x42d6,{0xbc,0xfb,0xb8,0xc8,0x09,0xfa,0x54,0x94}};
static const GUID facade_xml_io_iid={0x6cd0e74e,0xee65,0x4489,{0x9e,0xbf,0xca,0x43,0xe8,0x7b,0xa6,0x37}};
static const GUID facade_unknown_iid={0x00000000,0x0000,0x0000,{0xc0,0x00,0x00,0x00,0x00,0x00,0x00,0x46}};
static const GUID facade_agile_iid={0x94ea2b94,0xe9cc,0x49e0,{0xc0,0xff,0xee,0x64,0xca,0x8f,0x5b,0x90}};
static const GUID facade_destination_list_clsid={0x77f10cf0,0x3db5,0x4966,{0xb5,0x20,0xb7,0xc5,0x4f,0xd3,0x5e,0xd6}};
static const GUID facade_object_collection_clsid={0x2d3468c1,0x36a7,0x43b6,{0xac,0x24,0xd3,0xf0,0x2f,0xd9,0x60,0x7a}};
static const GUID facade_shell_link_clsid={0x00021401,0x0000,0x0000,{0xc0,0x00,0x00,0x00,0x00,0x00,0x00,0x46}};
static const GUID facade_destination_list_iid={0x6332debf,0x87b5,0x4670,{0x90,0xc0,0x5e,0x57,0xb4,0x08,0xa4,0x9e}};
static const GUID facade_object_array_iid={0x92ca9dcd,0x5622,0x4bba,{0xa8,0x05,0x5e,0x9f,0x54,0x1b,0xd8,0xc9}};
static const GUID facade_object_collection_iid={0x5632b1a4,0xe38a,0x400a,{0x92,0x8a,0xd4,0xcd,0x63,0x23,0x02,0x95}};
static const GUID facade_shell_link_iid={0x000214f9,0x0000,0x0000,{0xc0,0x00,0x00,0x00,0x00,0x00,0x00,0x46}};
static const GUID facade_property_store_iid={0x886d8eeb,0x8cf2,0x4446,{0x8d,0x02,0xcd,0xba,0x1d,0xbd,0xcf,0x99}};
static const PROPERTYKEY facade_title_key={{0xf29f85e0,0x4ff9,0x1068,{0xab,0x91,0x08,0x00,0x2b,0x27,0xb3,0xd9}},2};

// Keyboard layout serial: window.c bumps it on WM_INPUTLANGCHANGE, the C3
// runtime compares on its explicit poll (pinned events.rs forwards to platform).
static __declspec(thread) uint64_t keyboard_layout_serial;
uint64_t platform_keyboard_layout_serial(void){return keyboard_layout_serial;}

// 1 entered STA here (released by shutdown), 2 existing apartment borrowed.
static __declspec(thread) int facade_apartment;
static int facade_com(void){
    if(facade_apartment)return 1;
    HRESULT status=CoInitializeEx(NULL,COINIT_APARTMENTTHREADED);
    if(status==S_OK){facade_apartment=1;return 1;}
    if(status==S_FALSE){CoUninitialize();facade_apartment=2;return 1;}
    if(status==RPC_E_CHANGED_MODE){facade_apartment=2;return 1;}
    return 0;
}
// Strict UTF-8 -> NUL-terminated UTF-16; rejects invalid input and embedded NUL.
static wchar_t* facade_wide(const char* text,uint32_t length,uint32_t limit){
    if(length>limit||(length&&!text))return NULL;
    int units=0;
    if(length){units=MultiByteToWideChar(CP_UTF8,MB_ERR_INVALID_CHARS,text,(int)length,NULL,0);if(units<=0)return NULL;}
    wchar_t* output=calloc((size_t)units+1,sizeof(wchar_t));if(!output)return NULL;
    if(length&&MultiByteToWideChar(CP_UTF8,MB_ERR_INVALID_CHARS,text,(int)length,output,units)!=units){free(output);return NULL;}
    for(int i=0;i<units;i++)if(!output[i]){free(output);return NULL;}
    return output;
}
// Same as facade_wide but bounded in UTF-16 units (C3 counts toast XML in units).
static wchar_t* facade_wide_units(const char* text,uint32_t length,uint32_t unit_limit){
    if(length>unit_limit*3u)return NULL;
    wchar_t* output=facade_wide(text,length,unit_limit*3u);
    if(output&&wcslen(output)>unit_limit){free(output);return NULL;}
    return output;
}
static HSTRING facade_hstring(const wchar_t* text){
    HSTRING value=NULL;size_t length=wcslen(text);
    if(length>FACADE_TEXT_UNITS||FAILED(WindowsCreateString(text,(UINT32)length,&value)))return NULL;
    return value;
}
static wchar_t* facade_module_path(void){
    DWORD capacity=MAX_PATH;
    for(;;){
        wchar_t* path=calloc(capacity,sizeof(wchar_t));if(!path)return NULL;
        DWORD length=GetModuleFileNameW(NULL,path,capacity);
        if(length&&length<capacity)return path;
        free(path);if(!length||capacity>=FACADE_TEXT_UNITS)return NULL;capacity*=2;
    }
}

// 1 id+name, 2 id only (name unavailable), -1 failure, 0 bad packet.
int platform_keyboard_layout_query(KeyboardLayoutPacket* output){
    if(!output)return 0;memset(output,0,sizeof(*output));
    wchar_t id[KL_NAMELENGTH]={0};
    if(!GetKeyboardLayoutNameW(id))return -1;
    size_t length=wcsnlen(id,KL_NAMELENGTH);
    if(!length||length>=KL_NAMELENGTH||length>=FACADE_KEYBOARD_ID_UNITS)return -1;
    for(size_t i=0;i<length;i++)if(!iswxdigit(id[i]))return -1;
    memcpy(output->id,id,length*sizeof(wchar_t));output->id_length=(uint32_t)length;
    wchar_t key[96];
    if(swprintf(key,96,L"System\\CurrentControlSet\\Control\\Keyboard Layouts\\%s",id)<0)return 2;
    DWORD bytes=sizeof(output->name);
    if(RegGetValueW(HKEY_LOCAL_MACHINE,key,L"Layout Text",RRF_RT_REG_SZ,NULL,output->name,&bytes)!=ERROR_SUCCESS||bytes<sizeof(wchar_t)){memset(output->name,0,sizeof(output->name));return 2;}
    output->name_length=(uint32_t)wcsnlen((const wchar_t*)output->name,FACADE_KEYBOARD_NAME_UNITS);
    if(output->name_length>=FACADE_KEYBOARD_NAME_UNITS){memset(output->name,0,sizeof(output->name));output->name_length=0;return 2;}
    return 1;
}

// 1 auto-hide, 0 always visible, <0 unavailable (pinned treats as false).
int platform_auto_hide_scrollbars(void){
    if(!facade_com())return -2;
    HSTRING name=facade_hstring(L"Windows.UI.ViewManagement.UISettings");if(!name)return -1;
    IInspectable* instance=NULL;__x_ABI_CWindows_CUI_CViewManagement_CIUISettings5* settings=NULL;int result=-1;boolean value=0;
    if(SUCCEEDED(RoActivateInstance(name,&instance))&&SUCCEEDED(instance->lpVtbl->QueryInterface(instance,&facade_ui_settings5_iid,(void**)&settings))&&SUCCEEDED(settings->lpVtbl->get_AutoHideScrollBars(settings,&value)))result=value?1:0;
    if(settings)settings->lpVtbl->Release(settings);
    if(instance)instance->lpVtbl->Release(instance);
    WindowsDeleteString(name);return result;
}

int platform_has_package_identity(void){
    UINT32 length=0;LONG result=GetCurrentPackageFullName(&length,NULL);
    return result==ERROR_INSUFFICIENT_BUFFER?1:0;
}
int platform_set_app_user_model_id(const char* identifier,uint32_t length){
    wchar_t* wide=facade_wide(identifier,length,1024);if(!wide||!*wide){free(wide);return 0;}
    HRESULT status=SetCurrentProcessExplicitAppUserModelID(wide);free(wide);
    return SUCCEEDED(status)?1:-1;
}
void platform_message_beep(void){(void)MessageBeep(MB_OK);}

typedef struct { HANDLE handle; wchar_t* reason; } IdleRequest;
void* platform_idle_sleep_open(const char* reason,uint32_t length){
    wchar_t* wide=facade_wide(reason,length,1024);if(!wide)return NULL;
    IdleRequest* request=calloc(1,sizeof(*request));if(!request){free(wide);return NULL;}
    REASON_CONTEXT context;memset(&context,0,sizeof(context));
    context.Version=POWER_REQUEST_CONTEXT_VERSION;context.Flags=POWER_REQUEST_CONTEXT_SIMPLE_STRING;
    context.Reason.SimpleReasonString=wide;
    // PowerCreateRequest may retain the reason pointer; keep it alive with the handle.
    HANDLE handle=PowerCreateRequest(&context);
    if(handle==INVALID_HANDLE_VALUE||!handle){free(wide);free(request);return NULL;}
    if(!PowerSetRequest(handle,PowerRequestSystemRequired)){CloseHandle(handle);free(wide);free(request);return NULL;}
    request->handle=handle;request->reason=wide;return request;
}
void platform_idle_sleep_close(void* value){
    IdleRequest* request=value;if(!request)return;
    PowerClearRequest(request->handle,PowerRequestSystemRequired);CloseHandle(request->handle);
    free(request->reason);free(request);
}

// Restart: pinned waits for this pid in PowerShell, then Start-Process. Paths
// travel through child environment only; absolute System32 PowerShell avoids
// PATH lookup. Returns 1 spawned, 0 bad input, -1 spawn failure.
static const wchar_t facade_restart_script[]=
    L"$pidToWaitFor = $env:GPUI_C3_RESTART_PID\n"
    L"$exePath = $env:GPUI_C3_RESTART_EXECUTABLE\n"
    L"$argumentList = $env:GPUI_C3_RESTART_ARGUMENTS\n"
    L"[Environment]::SetEnvironmentVariable('GPUI_C3_RESTART_PID', $null)\n"
    L"[Environment]::SetEnvironmentVariable('GPUI_C3_RESTART_EXECUTABLE', $null)\n"
    L"[Environment]::SetEnvironmentVariable('GPUI_C3_RESTART_ARGUMENTS', $null)\n"
    L"while ($true) {\n"
    L"    $process = Get-Process -Id $pidToWaitFor -ErrorAction SilentlyContinue\n"
    L"    if (-not $process) {\n"
    L"        if ([string]::IsNullOrEmpty($argumentList)) { Start-Process -FilePath $exePath }\n"
    L"        else { Start-Process -FilePath $exePath -ArgumentList $argumentList }\n"
    L"        break\n"
    L"    }\n"
    L"    Start-Sleep -Seconds 0.1\n"
    L"}\n";
static wchar_t* facade_base64(const unsigned char* bytes,size_t length){
    static const char table[]="ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
    size_t units=(length+2)/3*4;wchar_t* output=calloc(units+1,sizeof(wchar_t));if(!output)return NULL;
    size_t o=0;
    for(size_t i=0;i<length;i+=3){
        uint32_t value=(uint32_t)bytes[i]<<16;
        if(i+1<length)value|=(uint32_t)bytes[i+1]<<8;
        if(i+2<length)value|=bytes[i+2];
        output[o++]=(wchar_t)table[(value>>18)&63];output[o++]=(wchar_t)table[(value>>12)&63];
        output[o++]=i+1<length?(wchar_t)table[(value>>6)&63]:L'=';
        output[o++]=i+2<length?(wchar_t)table[value&63]:L'=';
    }
    return output;
}
int platform_app_restart(const char* path,uint32_t path_length,const char* arguments,uint32_t arguments_length){
    wchar_t* executable=path_length?facade_wide(path,path_length,FACADE_TEXT_UNITS-1):facade_module_path();
    wchar_t* list=facade_wide(arguments,arguments_length,FACADE_TEXT_UNITS-1);
    wchar_t* encoded=facade_base64((const unsigned char*)facade_restart_script,sizeof(facade_restart_script)-sizeof(wchar_t));
    wchar_t system[MAX_PATH];UINT system_length=GetSystemDirectoryW(system,MAX_PATH);
    int result=0;wchar_t* command=NULL;wchar_t powershell[MAX_PATH+64];
    if(!executable||!*executable||!list||!encoded||!system_length||system_length>=MAX_PATH)goto done;
    if(swprintf(powershell,MAX_PATH+64,L"%s\\WindowsPowerShell\\v1.0\\powershell.exe",system)<0)goto done;
    size_t command_units=wcslen(powershell)+wcslen(encoded)+64;
    command=calloc(command_units,sizeof(wchar_t));if(!command)goto done;
    if(swprintf(command,command_units,L"\"%s\" -NoProfile -NonInteractive -EncodedCommand %s",powershell,encoded)<0)goto done;
    wchar_t pid[16];swprintf(pid,16,L"%lu",(unsigned long)GetCurrentProcessId());
    result=-1;
    if(SetEnvironmentVariableW(L"GPUI_C3_RESTART_PID",pid)&&SetEnvironmentVariableW(L"GPUI_C3_RESTART_EXECUTABLE",executable)&&SetEnvironmentVariableW(L"GPUI_C3_RESTART_ARGUMENTS",*list?list:NULL)){
        STARTUPINFOW startup;PROCESS_INFORMATION process;memset(&startup,0,sizeof(startup));memset(&process,0,sizeof(process));startup.cb=sizeof(startup);
        if(CreateProcessW(powershell,command,NULL,NULL,FALSE,CREATE_NO_WINDOW,NULL,NULL,&startup,&process)){CloseHandle(process.hThread);CloseHandle(process.hProcess);result=1;}
    }
    SetEnvironmentVariableW(L"GPUI_C3_RESTART_PID",NULL);SetEnvironmentVariableW(L"GPUI_C3_RESTART_EXECUTABLE",NULL);SetEnvironmentVariableW(L"GPUI_C3_RESTART_ARGUMENTS",NULL);
done:
    free(command);free(encoded);free(list);free(executable);return result;
}

// System notifications. The Activated handler runs on a WinRT thread; it only
// copies bounded raw UTF-16 into a locked queue and wakes the owner thread.
static SRWLOCK toast_lock=SRWLOCK_INIT;
static ToastResponsePacket toast_queue[FACADE_TOAST_QUEUE_LIMIT];
static unsigned toast_head,toast_count;static int toast_overflow;
static DWORD toast_owner;
static __x_ABI_CWindows_CUI_CNotifications_CIToastNotifier* toast_notifier;
typedef struct ToastHandler { __FITypedEventHandler_2_Windows__CUI__CNotifications__CToastNotification_IInspectable iface; LONG references; char tag[16]; } ToastHandler;
static HRESULT STDMETHODCALLTYPE toast_handler_query(__FITypedEventHandler_2_Windows__CUI__CNotifications__CToastNotification_IInspectable* self,REFIID iid,void** output){
    if(!output)return E_POINTER;
    if(IsEqualGUID(iid,&facade_unknown_iid)||IsEqualGUID(iid,&facade_agile_iid)||IsEqualGUID(iid,&facade_toast_handler_iid)){*output=self;InterlockedIncrement(&((ToastHandler*)self)->references);return S_OK;}
    *output=NULL;return E_NOINTERFACE;
}
static ULONG STDMETHODCALLTYPE toast_handler_add(__FITypedEventHandler_2_Windows__CUI__CNotifications__CToastNotification_IInspectable* self){return (ULONG)InterlockedIncrement(&((ToastHandler*)self)->references);}
static ULONG STDMETHODCALLTYPE toast_handler_release(__FITypedEventHandler_2_Windows__CUI__CNotifications__CToastNotification_IInspectable* self){
    LONG count=InterlockedDecrement(&((ToastHandler*)self)->references);if(!count)free(self);return (ULONG)count;
}
static HRESULT STDMETHODCALLTYPE toast_handler_invoke(__FITypedEventHandler_2_Windows__CUI__CNotifications__CToastNotification_IInspectable* self,__x_ABI_CWindows_CUI_CNotifications_CIToastNotification* sender,IInspectable* arguments){
    (void)sender;ToastHandler* handler=(ToastHandler*)self;
    ToastResponsePacket packet;memset(&packet,0,sizeof(packet));memcpy(packet.tag,handler->tag,16);
    __x_ABI_CWindows_CUI_CNotifications_CIToastActivatedEventArgs* activated=NULL;HSTRING value=NULL;
    if(arguments&&SUCCEEDED(arguments->lpVtbl->QueryInterface(arguments,&facade_toast_activated_iid,(void**)&activated))&&SUCCEEDED(activated->lpVtbl->get_Arguments(activated,&value))&&value){
        UINT32 length=0;const wchar_t* raw=WindowsGetStringRawBuffer(value,&length);
        if(length>FACADE_TOAST_RESPONSE_UNITS){packet.truncated=1;length=FACADE_TOAST_RESPONSE_UNITS;}
        if(raw&&length)memcpy(packet.units,raw,length*sizeof(wchar_t));
        packet.length=length;
    }
    if(value)WindowsDeleteString(value);
    if(activated)activated->lpVtbl->Release(activated);
    AcquireSRWLockExclusive(&toast_lock);
    if(toast_count==FACADE_TOAST_QUEUE_LIMIT)toast_overflow=1;
    else{toast_queue[(toast_head+toast_count)%FACADE_TOAST_QUEUE_LIMIT]=packet;toast_count++;}
    DWORD owner=toast_owner;
    ReleaseSRWLockExclusive(&toast_lock);
    if(owner)PostThreadMessageW(owner,WM_NULL,0,0);
    return S_OK;
}
static __FITypedEventHandler_2_Windows__CUI__CNotifications__CToastNotification_IInspectableVtbl toast_handler_vtable={toast_handler_query,toast_handler_add,toast_handler_release,toast_handler_invoke};

// Pinned registers HKCU AppUserModelId DisplayName for unpackaged toasts;
// only reached from explicit show_system_notification. 1 ready, <=0 failure.
int platform_toast_open(int packaged,const char* identifier,uint32_t identifier_length,const char* name,uint32_t name_length){
    // One notifier owner thread: its STA holds the notifier and receives wakes.
    if(toast_notifier)return toast_owner==GetCurrentThreadId()?1:-1;
    if(!facade_com())return -2;
    wchar_t* id=facade_wide(identifier,identifier_length,1024);wchar_t* display=facade_wide(name,name_length,1024);
    HSTRING class_name=facade_hstring(L"Windows.UI.Notifications.ToastNotificationManager");HSTRING hid=NULL;
    __x_ABI_CWindows_CUI_CNotifications_CIToastNotificationManagerStatics* statics=NULL;int result=-1;
    if(!packaged&&(!id||!*id||!display||wcschr(id,L'\\'))){result=0;goto done;}
    if(!class_name||FAILED(RoGetActivationFactory(class_name,&facade_toast_statics_iid,(void**)&statics)))goto done;
    if(packaged){if(SUCCEEDED(statics->lpVtbl->CreateToastNotifier(statics,&toast_notifier)))result=1;goto done;}
    {
        size_t units=wcslen(id)+48;wchar_t* path=calloc(units,sizeof(wchar_t));HKEY key=NULL;
        if(path&&swprintf(path,units,L"Software\\Classes\\AppUserModelId\\%s",id)>=0&&RegCreateKeyExW(HKEY_CURRENT_USER,path,0,NULL,0,KEY_SET_VALUE,NULL,&key,NULL)==ERROR_SUCCESS){
            RegSetValueExW(key,L"DisplayName",0,REG_SZ,(const BYTE*)display,(DWORD)((wcslen(display)+1)*sizeof(wchar_t)));RegCloseKey(key);
        }
        free(path);
    }
    hid=facade_hstring(id);
    if(hid&&SUCCEEDED(statics->lpVtbl->CreateToastNotifierWithId(statics,hid,&toast_notifier)))result=1;
done:
    if(result==1){AcquireSRWLockExclusive(&toast_lock);toast_owner=GetCurrentThreadId();ReleaseSRWLockExclusive(&toast_lock);}
    if(hid)WindowsDeleteString(hid);
    if(statics)statics->lpVtbl->Release(statics);
    if(class_name)WindowsDeleteString(class_name);
    free(id);free(display);return result;
}
// Returns a retained IToastNotification for hide/release, or NULL.
void* platform_toast_show(const char* xml,uint32_t xml_length,const char* tag){
    if(!toast_notifier||!tag)return NULL;
    wchar_t* wide=facade_wide_units(xml,xml_length,FACADE_TEXT_UNITS-1);wchar_t wide_tag[17];
    for(int i=0;i<16;i++)wide_tag[i]=(wchar_t)(unsigned char)tag[i];wide_tag[16]=0;
    HSTRING document_class=facade_hstring(L"Windows.Data.Xml.Dom.XmlDocument"),toast_class=facade_hstring(L"Windows.UI.Notifications.ToastNotification"),content=wide?facade_hstring(wide):NULL,htag=facade_hstring(wide_tag);
    IInspectable* instance=NULL;__x_ABI_CWindows_CData_CXml_CDom_CIXmlDocumentIO* io=NULL;__x_ABI_CWindows_CData_CXml_CDom_CIXmlDocument* document=NULL;
    __x_ABI_CWindows_CUI_CNotifications_CIToastNotificationFactory* factory=NULL;__x_ABI_CWindows_CUI_CNotifications_CIToastNotification* toast=NULL;
    __x_ABI_CWindows_CUI_CNotifications_CIToastNotification2* toast2=NULL;ToastHandler* handler=NULL;void* result=NULL;EventRegistrationToken token;
    if(!document_class||!toast_class||!content||!htag)goto done;
    if(FAILED(RoActivateInstance(document_class,&instance))||FAILED(instance->lpVtbl->QueryInterface(instance,&facade_xml_io_iid,(void**)&io))||FAILED(io->lpVtbl->LoadXml(io,content)))goto done;
    if(FAILED(instance->lpVtbl->QueryInterface(instance,&facade_xml_document_iid,(void**)&document)))goto done;
    if(FAILED(RoGetActivationFactory(toast_class,&facade_toast_factory_iid,(void**)&factory))||FAILED(factory->lpVtbl->CreateToastNotification(factory,document,&toast)))goto done;
    if(FAILED(toast->lpVtbl->QueryInterface(toast,&facade_toast2_iid,(void**)&toast2))||FAILED(toast2->lpVtbl->put_Tag(toast2,htag)))goto done;
    handler=calloc(1,sizeof(*handler));if(!handler)goto done;
    handler->iface.lpVtbl=&toast_handler_vtable;handler->references=1;memcpy(handler->tag,tag,16);
    if(FAILED(toast->lpVtbl->add_Activated(toast,&handler->iface,&token)))goto done;
    if(FAILED(toast_notifier->lpVtbl->Show(toast_notifier,toast)))goto done;
    result=toast;toast=NULL;
done:
    if(handler)handler->iface.lpVtbl->Release(&handler->iface);
    if(toast2)toast2->lpVtbl->Release(toast2);
    if(toast)toast->lpVtbl->Release(toast);
    if(factory)factory->lpVtbl->Release(factory);
    if(document)document->lpVtbl->Release(document);
    if(io)io->lpVtbl->Release(io);
    if(instance)instance->lpVtbl->Release(instance);
    if(htag)WindowsDeleteString(htag);
    if(content)WindowsDeleteString(content);
    if(toast_class)WindowsDeleteString(toast_class);
    if(document_class)WindowsDeleteString(document_class);
    free(wide);return result;
}
int platform_toast_hide(void* value){
    __x_ABI_CWindows_CUI_CNotifications_CIToastNotification* toast=value;
    if(!toast_notifier||!toast)return 0;
    return SUCCEEDED(toast_notifier->lpVtbl->Hide(toast_notifier,toast))?1:-1;
}
void platform_toast_release(void* value){__x_ABI_CWindows_CUI_CNotifications_CIToastNotification* toast=value;if(toast)toast->lpVtbl->Release(toast);}
// -1 overflow (reported once), else pending count.
int platform_toast_response_count(void){
    AcquireSRWLockExclusive(&toast_lock);int result;
    if(toast_overflow){toast_overflow=0;result=-1;}else result=(int)toast_count;
    ReleaseSRWLockExclusive(&toast_lock);return result;
}
int platform_toast_response_next(ToastResponsePacket* output){
    if(!output)return 0;
    AcquireSRWLockExclusive(&toast_lock);int result=0;
    if(toast_count){*output=toast_queue[toast_head];toast_head=(toast_head+1)%FACADE_TOAST_QUEUE_LIMIT;toast_count--;result=1;}
    ReleaseSRWLockExclusive(&toast_lock);return result;
}

// Jump list (destination_list.rs). C3 decodes removed descriptions and builds
// arguments; native only copies bounded raw UTF-16 and commits shell links.
static IShellLinkW* facade_shell_link(const wchar_t* executable,const JumpLinkPacket* packet){
    wchar_t* arguments=facade_wide(packet->arguments,packet->arguments_length,FACADE_TEXT_UNITS-1);
    wchar_t* description=facade_wide(packet->description,packet->description_length,FACADE_JUMP_DESCRIPTION_UNITS*3);
    wchar_t* title=facade_wide(packet->title,packet->title_length,FACADE_JUMP_DESCRIPTION_UNITS*3);
    IShellLinkW* link=NULL;IPropertyStore* store=NULL;int valid=0;
    if(arguments&&description&&title&&SUCCEEDED(CoCreateInstance(&facade_shell_link_clsid,NULL,CLSCTX_INPROC_SERVER,&facade_shell_link_iid,(void**)&link))){
        valid=SUCCEEDED(link->lpVtbl->SetPath(link,executable))&&SUCCEEDED(link->lpVtbl->SetArguments(link,arguments))&&SUCCEEDED(link->lpVtbl->SetDescription(link,description));
        if(valid&&packet->folder_icon)valid=SUCCEEDED(link->lpVtbl->SetIconLocation(link,L"explorer.exe",0));
        if(valid&&SUCCEEDED(link->lpVtbl->QueryInterface(link,&facade_property_store_iid,(void**)&store))){
            PROPVARIANT value;PropVariantInit(&value);size_t bytes=(wcslen(title)+1)*sizeof(wchar_t);
            value.pwszVal=CoTaskMemAlloc(bytes);
            if(value.pwszVal){memcpy(value.pwszVal,title,bytes);value.vt=VT_LPWSTR;valid=SUCCEEDED(store->lpVtbl->SetValue(store,&facade_title_key,&value))&&SUCCEEDED(store->lpVtbl->Commit(store));}
            else valid=0;
            PropVariantClear(&value);store->lpVtbl->Release(store);
        }else valid=0;
    }
    if(!valid&&link){link->lpVtbl->Release(link);link=NULL;}
    free(arguments);free(description);free(title);return link;
}
void* platform_jump_list_begin(JumpRemovedPacket* removed){
    if(!removed||!facade_com())return NULL;
    memset(removed,0,sizeof(*removed));
    ICustomDestinationList* list=NULL;IObjectArray* items=NULL;UINT slots=0,count=0;
    if(FAILED(CoCreateInstance(&facade_destination_list_clsid,NULL,CLSCTX_INPROC_SERVER,&facade_destination_list_iid,(void**)&list)))return NULL;
    if(FAILED(list->lpVtbl->BeginList(list,&slots,&facade_object_array_iid,(void**)&items))){list->lpVtbl->Release(list);return NULL;}
    if(FAILED(items->lpVtbl->GetCount(items,&count)))count=0;
    for(UINT i=0;i<count;i++){
        if(removed->count==FACADE_JUMP_REMOVED_LIMIT){removed->overflow=1;break;}
        IShellLinkW* link=NULL;
        if(FAILED(items->lpVtbl->GetAt(items,i,&facade_shell_link_iid,(void**)&link))){removed->overflow=1;continue;}
        // One spare unit: a description the packet cannot hold fills it and is rejected.
        wchar_t buffer[FACADE_JUMP_DESCRIPTION_UNITS+1];memset(buffer,0,sizeof(buffer));
        if(SUCCEEDED(link->lpVtbl->GetDescription(link,buffer,(int)FACADE_JUMP_DESCRIPTION_UNITS+1))){
            size_t length=wcsnlen(buffer,FACADE_JUMP_DESCRIPTION_UNITS+1);
            if(length<FACADE_JUMP_DESCRIPTION_UNITS){memcpy(removed->units[removed->count],buffer,length*sizeof(wchar_t));removed->lengths[removed->count]=(uint32_t)length;removed->count++;}
            else removed->overflow=1;
        }else removed->overflow=1;
        link->lpVtbl->Release(link);
    }
    items->lpVtbl->Release(items);return list;
}
void platform_jump_list_abort(void* value){ICustomDestinationList* list=value;if(list){list->lpVtbl->AbortList(list);list->lpVtbl->Release(list);}}
static int facade_collection(const wchar_t* executable,const JumpLinkPacket* links,uint32_t count,IObjectCollection** output){
    *output=NULL;IObjectCollection* collection=NULL;
    if(FAILED(CoCreateInstance(&facade_object_collection_clsid,NULL,CLSCTX_INPROC_SERVER,&facade_object_collection_iid,(void**)&collection)))return 0;
    for(uint32_t i=0;i<count;i++){
        IShellLinkW* link=facade_shell_link(executable,&links[i]);
        if(!link||FAILED(collection->lpVtbl->AddObject(collection,(IUnknown*)link))){if(link)link->lpVtbl->Release(link);collection->lpVtbl->Release(collection);return 0;}
        link->lpVtbl->Release(link);
    }
    *output=collection;return 1;
}
// Consumes the list handle. 1 committed, -1 failure (list aborted).
int platform_jump_list_commit(void* value,const JumpLinkPacket* recent,uint32_t recent_count,const JumpLinkPacket* tasks,uint32_t task_count){
    ICustomDestinationList* list=value;if(!list)return 0;
    if((recent_count&&!recent)||(task_count&&!tasks)){platform_jump_list_abort(list);return 0;}
    wchar_t* executable=facade_module_path();IObjectCollection* folders=NULL;IObjectCollection* actions=NULL;int result=-1;
    if(!executable||!facade_collection(executable,recent,recent_count,&folders)||!facade_collection(executable,tasks,task_count,&actions))goto done;
    if(recent_count&&FAILED(list->lpVtbl->AppendCategory(list,L"Recent Folders",(IObjectArray*)folders)))goto done;
    if(FAILED(list->lpVtbl->AddUserTasks(list,(IObjectArray*)actions)))goto done;
    if(SUCCEEDED(list->lpVtbl->CommitList(list)))result=1;
done:
    if(result!=1)list->lpVtbl->AbortList(list);
    list->lpVtbl->Release(list);
    if(folders)folders->lpVtbl->Release(folders);
    if(actions)actions->lpVtbl->Release(actions);
    free(executable);return result;
}

// Retires the notifier and any apartment entered here. Queued responses stay
// owned by the process-wide locked queue; C3 drains or ignores them.
void platform_app_facade_shutdown(void){
    if(toast_notifier){toast_notifier->lpVtbl->Release(toast_notifier);toast_notifier=NULL;}
    AcquireSRWLockExclusive(&toast_lock);toast_owner=0;toast_head=0;toast_count=0;toast_overflow=0;ReleaseSRWLockExclusive(&toast_lock);
    if(facade_apartment==1)CoUninitialize();
    facade_apartment=0;
}
uint32_t platform_app_facade_fact(uint32_t field){
    static const uint32_t facts[]={1,sizeof(KeyboardLayoutPacket),offsetof(KeyboardLayoutPacket,id_length),offsetof(KeyboardLayoutPacket,name),offsetof(KeyboardLayoutPacket,name_length),
        sizeof(ToastResponsePacket),offsetof(ToastResponsePacket,length),offsetof(ToastResponsePacket,units),
        sizeof(JumpLinkPacket),offsetof(JumpLinkPacket,description),offsetof(JumpLinkPacket,title),offsetof(JumpLinkPacket,folder_icon),
        sizeof(JumpRemovedPacket),offsetof(JumpRemovedPacket,lengths),offsetof(JumpRemovedPacket,units)};
    return field<sizeof(facts)/sizeof(facts[0])?facts[field]:UINT32_MAX;
}
