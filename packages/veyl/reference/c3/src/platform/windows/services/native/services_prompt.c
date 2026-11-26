// Pinned GPUI Windows window.rs prompt/dialog.rs callback semantics,
// Zed Industries, Apache-2.0. Private SDK-only bridge, no public native handles.
#define COBJMACROS
#define WIN32_LEAN_AND_MEAN
#define UNICODE
#define _UNICODE
#ifndef _WIN32_WINNT
#define _WIN32_WINNT 0x0600
#endif
#include <windows.h>
#include <commctrl.h>
#include <objbase.h>
#include <stdint.h>
#include <stdlib.h>
#include <wchar.h>
#include "async_prompt.h"
#pragma comment(linker, "\"/manifestdependency:type='win32' name='Microsoft.Windows.Common-Controls' version='6.0.0.0' processorArchitecture='*' publicKeyToken='6595b64144ccf1df' language='*'\"")

static __declspec(thread) AsyncPrompt* current_prompt;
static int internally_cancelled(void){return current_prompt && InterlockedCompareExchange(&current_prompt->cancelled,0,0)!=0;}
#include "async_paths.h"

static HRESULT CALLBACK prompt_callback(HWND window, UINT notification,
    WPARAM button, LPARAM data, LONG_PTR has_cancel) {
    (void)window; (void)data;
    if (notification == TDN_BUTTON_CLICKED && button == IDCANCEL && !has_cancel && !internally_cancelled()) return S_FALSE;
    return S_OK;
}

// The worker callback is injectable only in translation-unit tests. Production
// always constructs TaskDialogIndirect using its private copied request.
typedef int (*PromptShow)(const ServicePrompt*,int*);
static PromptShow async_show=&platform_services_prompt;
static BOOL CALLBACK cancel_prompt_window(HWND window,LPARAM ignored){
    (void)ignored;wchar_t name[32];int length=GetClassNameW(window,name,32);
    if(length==6 && !wcsncmp(name,L"#32770",6))(void)PostMessageW(window,WM_CLOSE,0,0);
    return TRUE;
}
static VOID CALLBACK cancel_prompt_timer(HWND window,UINT message,UINT_PTR id,DWORD ticks){
    (void)window;(void)message;(void)id;(void)ticks;
    if(internally_cancelled())(void)EnumThreadWindows(GetCurrentThreadId(),&cancel_prompt_window,0);
}
static DWORD WINAPI run_prompt(void* value){
    AsyncPrompt* request=value;current_prompt=request;
    HRESULT status=CoInitializeEx(NULL,COINIT_APARTMENTTHREADED);
    if(SUCCEEDED(status)){
        UINT_PTR timer=SetTimer(NULL,0,100,&cancel_prompt_timer);
        if(!timer)status=HRESULT_FROM_WIN32(GetLastError()?GetLastError():ERROR_GEN_FAILURE);
        else{
            if(internally_cancelled())status=HRESULT_FROM_WIN32(ERROR_CANCELLED);
            else status=request->path?async_path_show(request):async_show(&request->source,&request->selected);
            (void)KillTimer(NULL,timer);
        }
        CoUninitialize();
    }
    if(internally_cancelled())status=HRESULT_FROM_WIN32(ERROR_CANCELLED);
    request->status=status;current_prompt=NULL;return 0;
}
static void completed_prompt(AsyncPrompt* request){
    if(!request->thread || request->done)return;
    if(WaitForSingleObject(request->thread,0)==WAIT_OBJECT_0){
        CloseHandle(request->thread);request->thread=NULL;request->done=1;
    }
}
static void advance_prompts(PromptOwner* owner){
    if(owner->active){completed_prompt(owner->active);if(!owner->active->done)return;owner->active=NULL;}
    if(owner->closed)return;
    for(AsyncPrompt* request=owner->first;request;request=request->next){
        if(request->done)continue;
        if(InterlockedCompareExchange(&request->cancelled,0,0)){
            request->status=HRESULT_FROM_WIN32(ERROR_CANCELLED);request->done=1;continue;
        }
        request->thread=CreateThread(NULL,0,&run_prompt,request,0,NULL);
        if(!request->thread){request->status=HRESULT_FROM_WIN32(GetLastError()?GetLastError():ERROR_GEN_FAILURE);request->done=1;continue;}
        owner->active=request;return;
    }
}
// Preserve the existing synchronous close/release contract while pumping only
// sent messages needed by native modal owner calls. Ordinary queued input stays
// queued. This is deliberately not upstream's asynchronous when_idle API.
static void join_prompt(AsyncPrompt* request){
    while(request->thread && !request->done){
        DWORD result=MsgWaitForMultipleObjectsEx(1,&request->thread,INFINITE,QS_SENDMESSAGE,MWMO_INPUTAVAILABLE);
        if(result==WAIT_OBJECT_0){completed_prompt(request);break;}
        MSG ignored;(void)PeekMessageW(&ignored,NULL,0,0,PM_NOREMOVE|PM_QS_SENDMESSAGE);
        if(result==WAIT_FAILED)Sleep(1);
    }
}
void* platform_services_prompt_owner(void* window){
    if(!window || !IsWindow((HWND)window) || GetWindowThreadProcessId((HWND)window,NULL)!=GetCurrentThreadId())return NULL;
    PromptOwner* owner=calloc(1,sizeof(*owner));if(owner){owner->window=window;owner->thread=GetCurrentThreadId();}return owner;
}
void platform_services_prompt_owner_cancel(void* value){
    PromptOwner* owner=value;if(!owner || owner->thread!=GetCurrentThreadId())return;
    owner->closed=1;
    for(AsyncPrompt* request=owner->first;request;request=request->next){
        InterlockedExchange(&request->cancelled,1);
        if(!request->thread){request->done=1;request->status=HRESULT_FROM_WIN32(ERROR_CANCELLED);}
    }
}
void platform_services_prompt_owner_close(void* value){
    PromptOwner* owner=value;if(!owner || owner->thread!=GetCurrentThreadId())return;
    platform_services_prompt_owner_cancel(owner);
    if(owner->active)join_prompt(owner->active);
    AsyncPrompt* request=owner->first;
    while(request){AsyncPrompt* next=request->next;request->owner=NULL;request->next=NULL;request->source.owner=NULL;if(request->path)request->path->source.owner=NULL;request=next;}
    free(owner);
}
static int copy_prompt_text(wchar_t* output,size_t capacity,const wchar_t* source){
    if(!source){output[0]=0;return 1;}size_t length=wcsnlen(source,capacity);
    if(length>=capacity)return 0;memcpy(output,source,(length+1)*sizeof(wchar_t));return 1;
}
void* platform_services_prompt_start(void* value,const ServicePrompt* source){
    PromptOwner* owner=value;
    if(!owner || owner->thread!=GetCurrentThreadId() || owner->closed || owner->count>=64 || !source ||
        source->level>2 || !source->count || source->count>8 || !source->message || !source->buttons)return NULL;
    AsyncPrompt* request=calloc(1,sizeof(*request));if(!request)return NULL;
    request->source=*source;request->source.owner=owner->window;
    request->source.message=request->message;request->source.detail=source->detail?request->detail:NULL;request->source.buttons=request->buttons;
    if(!copy_prompt_text(request->message,2049,source->message) || !request->message[0] || !copy_prompt_text(request->detail,2049,source->detail))goto fail;
    for(uint32_t i=0;i<source->count;i++){
        if(source->buttons[i].kind>2 || !source->buttons[i].label || !copy_prompt_text(request->labels[i],257,source->buttons[i].label) || !request->labels[i][0])goto fail;
        request->buttons[i]=(ServiceButton){source->buttons[i].kind,request->labels[i]};
    }
    request->owner=owner;if(owner->last)owner->last->next=request;else owner->first=request;owner->last=request;owner->count++;
    advance_prompts(owner);return request;
fail:free(request);return NULL;
}
int platform_services_prompt_poll(void* value,int* selected){
    AsyncPrompt* request=value;if(!request || !selected)return -1;
    if(request->owner){if(request->owner->thread!=GetCurrentThreadId())return -1;advance_prompts(request->owner);}
    else completed_prompt(request);
    if(!request->done)return 0;
    if(InterlockedCompareExchange(&request->cancelled,0,0) || request->status==HRESULT_FROM_WIN32(ERROR_CANCELLED))return 2;
    if(FAILED(request->status))return -1;*selected=request->selected;return 1;
}
void platform_services_prompt_release(void* value){
    AsyncPrompt* request=value;if(!request)return;PromptOwner* owner=request->owner;
    if(owner && owner->thread!=GetCurrentThreadId())abort();
    InterlockedExchange(&request->cancelled,1);join_prompt(request);
    if(owner){
        AsyncPrompt** cursor=&owner->first;AsyncPrompt* previous=NULL;
        while(*cursor && *cursor!=request){previous=*cursor;cursor=&(*cursor)->next;}
        if(*cursor)*cursor=request->next;if(owner->last==request)owner->last=previous;
        if(owner->active==request)owner->active=NULL;owner->count--;advance_prompts(owner);
    }
    if(request->path){for(uint32_t i=0;i<request->path->result_count;i++)free(request->path->results[i]);free(request->path->results);free(request->path);}free(request);
}
int platform_services_prompt(const ServicePrompt* source, int* selected) {
    if (!source || !selected || !source->message || !source->buttons ||
        source->level > 2 || source->count == 0 || source->count > 8) return E_INVALIDARG;
    TASKDIALOG_BUTTON buttons[8];
    int has_cancel = 0;
    for (uint32_t i = 0; i < source->count; ++i) {
        if (source->buttons[i].kind > 2 || !source->buttons[i].label) return E_INVALIDARG;
        buttons[i].nButtonID = source->buttons[i].kind == 0 ? IDOK : source->buttons[i].kind == 1 ? IDCANCEL : -(int)i - 1;
        buttons[i].pszButtonText = source->buttons[i].label;
        if (buttons[i].nButtonID == IDCANCEL) has_cancel = 1;
    }
    TASKDIALOGCONFIG config = {0};
    config.cbSize = sizeof(config);
    config.hwndParent = source->owner;
    config.dwFlags = TDF_ALLOW_DIALOG_CANCELLATION;
    config.pszWindowTitle = source->level == 0 ? L"Info" : source->level == 1 ? L"Warning" : L"Critical";
    config.pszMainIcon = source->level == 0 ? TD_INFORMATION_ICON : source->level == 1 ? TD_WARNING_ICON : TD_ERROR_ICON;
    config.pszMainInstruction = source->message;
    config.pszContent = source->detail;
    config.cButtons = source->count;
    config.pButtons = buttons;
    config.pfCallback = prompt_callback;
    config.lpCallbackData = has_cancel;
    return TaskDialogIndirect(&config, selected, NULL, NULL);
}
// Headless callback verification; never constructs a dialog.
int platform_services_prompt_callback_check(uint32_t notification, uintptr_t button, int has_cancel) {
    return prompt_callback(NULL, notification, button, 0, has_cancel);
}

// Path and prompt requests share one owner FIFO and its cancellation/join rules.
void* platform_services_path_start(void* value,const ServicePathRequest* source){
    PromptOwner* owner=value;
    if(!owner || owner->thread!=GetCurrentThreadId() || owner->closed || owner->count>=64 || !source || source->kind>2 || source->multiple>3 || (source->kind==2 && source->multiple))return NULL;
    AsyncPrompt* request=calloc(1,sizeof(*request));if(!request)return NULL;
    AsyncPath* path=calloc(1,sizeof(*path));if(!path){free(request);return NULL;}
    request->path=path;path->source=*source;path->source.owner=owner->window;
    path->source.prompt=path->prompt;path->source.directory=path->directory;path->source.suggested=path->suggested;
    if(!copy_prompt_text(path->prompt,257,source->prompt) || !copy_prompt_text(path->directory,4097,source->directory) ||
        !copy_prompt_text(path->suggested,257,source->suggested)){free(path);free(request);return NULL;}
    request->owner=owner;if(owner->last)owner->last->next=request;else owner->first=request;owner->last=request;owner->count++;
    advance_prompts(owner);return request;
}
int platform_services_path_poll(void* value,wchar_t* output,uint32_t capacity){
    AsyncPrompt* request=value;if(!request || !request->path || !output || !capacity)return -1;
    int ignored;int status=platform_services_prompt_poll(request,&ignored);
    if(status!=1){
        if(status<0 && request->done && request->status==HRESULT_FROM_WIN32(ERROR_INSUFFICIENT_BUFFER))return -2;
        return status;
    }
    size_t length=wcsnlen(request->path->result,4097);
    if(!length)return -1;if(length>=capacity || length>=4097)return -2;
    memcpy(output,request->path->result,(length+1)*sizeof(wchar_t));return 1;
}

int platform_services_paths_poll(void* value,uint32_t* count){
    AsyncPrompt* request=value;if(!request || !request->path || !(request->path->source.multiple&2) || !count)return -1;
    int ignored;int status=platform_services_prompt_poll(request,&ignored);
    if(status!=1){if(status<0 && request->done && request->status==HRESULT_FROM_WIN32(ERROR_INSUFFICIENT_BUFFER))return -2;return status;}
    if(!request->path->result_count)return 2;*count=request->path->result_count;return 1;
}
int platform_services_paths_copy(void* value,uint32_t index,wchar_t* output,uint32_t capacity){
    uint32_t count=0;int status=platform_services_paths_poll(value,&count);if(status!=1)return status;
    AsyncPrompt* request=value;if(index>=count || !output || !capacity)return -1;
    wchar_t* path=request->path->results[index];if(!path)return -1;size_t length=wcsnlen(path,4097);
    if(!length || length>=4097)return -1;if(length>=capacity)return -2;memcpy(output,path,(length+1)*sizeof(wchar_t));return 1;
}
