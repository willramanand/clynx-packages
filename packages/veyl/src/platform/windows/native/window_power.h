// Adapted from pinned GPUI Windows platform.rs on_system_wake and
// handle_power_broadcast (f0d896f2c18a543335eb155f729d36b624695591),
// Zed Industries, Apache-2.0. The copied queue and checked C3 pump are original.
#pragma once
#define POWER_QUEUE_LIMIT 64u
typedef struct PowerSource {
    HWND window; HPOWERNOTIFY notification; DWORD thread;
    unsigned char events[POWER_QUEUE_LIMIT]; unsigned head,count; int overflow;
    struct PowerSource* next;
} PowerSource;
static __declspec(thread) PowerSource* power_sources;
static int power_pending(void) {
    for(PowerSource* source=power_sources;source;source=source->next)
        if(source->count||source->overflow)return 1;
    return 0;
}
static LRESULT CALLBACK power_window_proc(HWND window,UINT message,WPARAM wp,LPARAM lp) {
    PowerSource* source=(PowerSource*)GetWindowLongPtrW(window,GWLP_USERDATA);
    if(message==WM_NCCREATE){source=(PowerSource*)((CREATESTRUCTW*)lp)->lpCreateParams;SetWindowLongPtrW(window,GWLP_USERDATA,(LONG_PTR)source);}
    if(message==WM_POWERBROADCAST && source){
        unsigned char event=wp==PBT_APMSUSPEND?1:wp==PBT_APMRESUMEAUTOMATIC?2:0;
        if(event){
            if(source->count==POWER_QUEUE_LIMIT)source->overflow=1;
            else{source->events[(source->head+source->count)%POWER_QUEUE_LIMIT]=event;source->count++;}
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
    source->window=CreateWindowExW(0,name,L"",0,0,0,0,0,HWND_MESSAGE,NULL,instance,source);
    if(!source->window){free(source);return NULL;}
    source->notification=RegisterSuspendResumeNotification(source->window,DEVICE_NOTIFY_WINDOW_HANDLE);
    if(!source->notification){DestroyWindow(source->window);free(source);return NULL;}
    source->next=power_sources;power_sources=source;return source;
}
void platform_power_close(void* handle) {
    PowerSource* source=handle;if(!source||source->thread!=GetCurrentThreadId())return;
    PowerSource** cursor=&power_sources;while(*cursor&&*cursor!=source)cursor=&(*cursor)->next;
    if(!*cursor)return;
    *cursor=source->next;
    UnregisterSuspendResumeNotification(source->notification);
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
