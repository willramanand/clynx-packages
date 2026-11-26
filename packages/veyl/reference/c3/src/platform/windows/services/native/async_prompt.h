// Private shared dialog C boundary. GPUI dialog.rs f0d896f2c18a543335eb155f729d36b624695591,
// Zed Industries, Apache-2.0. Explicit C ownership/queue implementation original.
#pragma once
#include <windows.h>
#include <stdint.h>
typedef struct ServiceButton { uint32_t kind; const wchar_t* label; } ServiceButton;
typedef struct ServicePrompt {
    uint32_t level,count;const wchar_t* message;const wchar_t* detail;
    const ServiceButton* buttons;HWND owner;
} ServicePrompt;
typedef struct ServicePathRequest {
    uint32_t kind;const wchar_t* prompt;const wchar_t* directory;const wchar_t* suggested;HWND owner;uint32_t multiple; // bit 0: multiselect, bit 1: owned collection result
} ServicePathRequest;
typedef struct AsyncPath {
    ServicePathRequest source;wchar_t prompt[257],directory[4097],suggested[257],result[4097];
    wchar_t** results;uint32_t result_count;
} AsyncPath;
typedef struct AsyncPrompt AsyncPrompt;
typedef struct PromptOwner {HWND window;DWORD thread;AsyncPrompt* first;AsyncPrompt* last;AsyncPrompt* active;int closed;uint32_t count;} PromptOwner;
struct AsyncPrompt {
    PromptOwner* owner;AsyncPrompt* next;ServicePrompt source;ServiceButton buttons[8];
    wchar_t message[2049],detail[2049],labels[8][257];
    AsyncPath* path;HANDLE thread;volatile LONG cancelled;HRESULT status;int selected,done;
};
int platform_services_prompt(const ServicePrompt* source,int* selected);
void* platform_services_prompt_owner(void* window);
void platform_services_prompt_owner_cancel(void* value);
void platform_services_prompt_owner_close(void* value);
void* platform_services_prompt_start(void* owner,const ServicePrompt* source);
int platform_services_prompt_poll(void* value,int* selected);
void platform_services_prompt_release(void* value);
void* platform_services_path_start(void* owner,const ServicePathRequest* source);
int platform_services_path_poll(void* value,wchar_t* output,uint32_t capacity);
int platform_services_paths_poll(void* value,uint32_t* count);
int platform_services_paths_copy(void* value,uint32_t index,wchar_t* output,uint32_t capacity);
