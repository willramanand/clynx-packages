// Adapted from pinned GPUI Windows platform.rs on_system_wake and
// handle_power_broadcast (f0d896f2c18a543335eb155f729d36b624695591),
// Zed Industries, Apache-2.0. The copied queue and checked C3 pump are original.
// Power mode adapts platform.rs power_mode/on_power_mode_change (237-243,
// 871-896, 1401-1452): initial GetSystemPowerStatus, change-only events.
#pragma once
#define POWER_QUEUE_LIMIT 64u
typedef struct PowerSource {
    HWND window; HPOWERNOTIFY notification,saving; DWORD thread; int low_power;
    unsigned char events[POWER_QUEUE_LIMIT]; unsigned head,count; int overflow;
    struct PowerSource* next;
} PowerSource;
static __declspec(thread) PowerSource* power_sources;
static int power_pending(void) {
    for(PowerSource* source=power_sources;source;source=source->next)
        if(source->count||source->overflow)return 1;
    return 0;
}
static const GUID power_saving_status_guid={0xe00958c0,0xc213,0x4ace,{0xac,0x77,0xfe,0xcc,0xed,0x2e,0xee,0xa5}};
static void power_enqueue(PowerSource* source,unsigned char event){
    if(source->count==POWER_QUEUE_LIMIT)source->overflow=1;
    else{source->events[(source->head+source->count)%POWER_QUEUE_LIMIT]=event;source->count++;}
}
// 1 low power, 0 normal, -1 not a battery-saver packet (pinned power_saving_status).
static int power_saving_status(LPARAM lp){
    const POWERBROADCAST_SETTING* setting=(const POWERBROADCAST_SETTING*)lp;
    if(!setting||!IsEqualGUID(&setting->PowerSetting,&power_saving_status_guid)||setting->DataLength!=4)return -1;
    DWORD data;memcpy(&data,setting->Data,sizeof(data));
    return data==0?0:data==1?1:-1;
}
// Test hook: builds a broadcast packet (0 saving GUID, 1 other GUID) and decodes it.
int platform_power_saving_decode(uint32_t other_guid,uint32_t data_length,uint32_t data){
    union { POWERBROADCAST_SETTING setting; unsigned char bytes[sizeof(POWERBROADCAST_SETTING)+8]; } packet;
    memset(&packet,0,sizeof(packet));
    packet.setting.PowerSetting=power_saving_status_guid;
    if(other_guid)packet.setting.PowerSetting.Data1^=1u;
    packet.setting.DataLength=data_length;memcpy(packet.setting.Data,&data,sizeof(data));
    return power_saving_status((LPARAM)&packet.setting);
}
static LRESULT CALLBACK power_window_proc(HWND window,UINT message,WPARAM wp,LPARAM lp) {
    PowerSource* source=(PowerSource*)GetWindowLongPtrW(window,GWLP_USERDATA);
    if(message==WM_NCCREATE){source=(PowerSource*)((CREATESTRUCTW*)lp)->lpCreateParams;SetWindowLongPtrW(window,GWLP_USERDATA,(LONG_PTR)source);}
    if(message==WM_POWERBROADCAST && source){
        unsigned char event=wp==PBT_APMSUSPEND?1:wp==PBT_APMRESUMEAUTOMATIC?2:0;
        if(event)power_enqueue(source,event);
        else if(wp==PBT_POWERSETTINGCHANGE){
            int low=power_saving_status(lp);
            if(low>=0&&low!=source->low_power){source->low_power=low;power_enqueue(source,3);}
        }
        return TRUE;
    }
    return DefWindowProcW(window,message,wp,lp);
}
void* platform_power_open(void) {
    HINSTANCE instance=GetModuleHandleW(NULL);
    const wchar_t* name=L"GpuiC3PowerSource";
    WNDCLASSEXW cls={.cbSize=sizeof(cls),.lpfnWndProc=power_window_proc,.hInstance=instance,.lpszClassName=name};
    if(!RegisterClassExW(&cls)&&GetLastError()!=ERROR_CLASS_ALREADY_EXISTS)return NULL;
    PowerSource* source=calloc(1,sizeof(*source));if(!source)return NULL;
    source->thread=GetCurrentThreadId();
    SYSTEM_POWER_STATUS status;if(GetSystemPowerStatus(&status))source->low_power=status.SystemStatusFlag==1;
    source->window=CreateWindowExW(0,name,L"",0,0,0,0,0,HWND_MESSAGE,NULL,instance,source);
    if(!source->window){free(source);return NULL;}
    source->notification=RegisterSuspendResumeNotification(source->window,DEVICE_NOTIFY_WINDOW_HANDLE);
    if(!source->notification){DestroyWindow(source->window);free(source);return NULL;}
    // Pinned logs and continues when the power-setting registration fails.
    source->saving=RegisterPowerSettingNotification(source->window,&power_saving_status_guid,DEVICE_NOTIFY_WINDOW_HANDLE);
    source->next=power_sources;power_sources=source;return source;
}
void platform_power_close(void* handle) {
    PowerSource* source=handle;if(!source||source->thread!=GetCurrentThreadId())return;
    PowerSource** cursor=&power_sources;while(*cursor&&*cursor!=source)cursor=&(*cursor)->next;
    if(!*cursor)return;
    *cursor=source->next;
    UnregisterSuspendResumeNotification(source->notification);
    if(source->saving)UnregisterPowerSettingNotification(source->saving);
    DestroyWindow(source->window);free(source);
}
int platform_power_count(void* handle) {
    PowerSource* source=handle;if(!source||source->thread!=GetCurrentThreadId())return -2;
    if(source->overflow){source->overflow=0;return -1;}
    return (int)source->count;
}
int platform_power_next(void* handle) {
    PowerSource* source=handle;if(!source||source->thread!=GetCurrentThreadId()||!source->count)return 0;
    int event=source->events[source->head];source->head=(source->head+1)%POWER_QUEUE_LIMIT;source->count--;return event;
}
// 1 low power, 0 high power, -1 unavailable. A live source reports its cached
// broadcast state; otherwise the current GetSystemPowerStatus flag.
int platform_power_mode(void* handle) {
    PowerSource* source=handle;
    if(source){if(source->thread!=GetCurrentThreadId())return -1;return source->low_power?1:0;}
    SYSTEM_POWER_STATUS status;if(!GetSystemPowerStatus(&status))return -1;
    return status.SystemStatusFlag==1;
}
