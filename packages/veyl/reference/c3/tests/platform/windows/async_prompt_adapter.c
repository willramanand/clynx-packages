// Dedicated STA + fake prompt body; owned hidden HWND only. Never displays a
// user dialog, injects input, changes settings or reads/writes user files.
#define _WIN32_WINNT 0x0A00
#include <stdio.h>
#include "../../../src/platform/windows/services/native/services_prompt.c"
#include "../../../src/platform/windows/native/window.c"
static volatile LONG entered[4],exited[4],active[4],sent,fail_next;
static HANDLE gates[4];static DWORD foreground;static WNDPROC prior_proc;
static void require_prompt(int yes,int code){if(!yes){fprintf(stderr,"ASYNC PROMPT FAILED: %d\n",code);exit(code);}}
static void await_count(volatile LONG* value,LONG count,int code){
    ULONGLONG until=GetTickCount64()+5000;
    while(InterlockedCompareExchange(value,0,0)<count && GetTickCount64()<until)Sleep(1);
    require_prompt(InterlockedCompareExchange(value,0,0)>=count,code);
}
static int fake_prompt(const ServicePrompt* source,int* selected){
    unsigned index=(unsigned)(source->message[0]-L'A');require_prompt(index<4,1);
    require_prompt(GetCurrentThreadId()!=foreground && source->buttons[0].label[0]==L'G',2);
    APTTYPE type;APTTYPEQUALIFIER qualifier;require_prompt(SUCCEEDED(CoGetApartmentType(&type,&qualifier)) && (type==APTTYPE_STA || type==APTTYPE_MAINSTA),3);
    require_prompt(prompt_callback(NULL,TDN_BUTTON_CLICKED,IDCANCEL,0,0)==S_FALSE,4);
    if(InterlockedExchange(&fail_next,0))return E_FAIL;
    InterlockedIncrement(&active[index]);InterlockedIncrement(&entered[index]);
    ULONGLONG until=GetTickCount64()+5000;
    while(!internally_cancelled() && WaitForSingleObject(gates[index],0)!=WAIT_OBJECT_0 && GetTickCount64()<until)Sleep(1);
    require_prompt(GetTickCount64()<until,5);
    if(index==3){
        require_prompt(internally_cancelled(),6);
        require_prompt(prompt_callback(NULL,TDN_BUTTON_CLICKED,IDCANCEL,0,0)==S_OK,7);
        (void)SendMessageW(source->owner,WM_APP+73,0,0);
    }
    InterlockedDecrement(&active[index]);InterlockedIncrement(&exited[index]);*selected=-1;return S_OK;
}
static PromptOwner* fake_owner(void){PromptOwner* owner=calloc(1,sizeof(*owner));require_prompt(owner!=NULL,8);owner->window=(HWND)(uintptr_t)1;owner->thread=foreground;return owner;}
static AsyncPrompt* submit(PromptOwner* owner,wchar_t letter){
    wchar_t message[2]={letter,0},label[3]=L"Go";ServiceButton button={2,label};
    ServicePrompt source={0,1,message,NULL,&button,NULL};AsyncPrompt* request=platform_services_prompt_start(owner,&source);
    message[0]=L'X';label[0]=L'X';require_prompt(request!=NULL,9);return request;
}
static void fake_queue(void){
    PromptOwner* owner=fake_owner();PromptOwner* other=fake_owner();
    AsyncPrompt* first=submit(owner,L'A');await_count(&entered[0],1,10);
    AsyncPrompt* queued=submit(owner,L'B');AsyncPrompt* independent=submit(other,L'C');await_count(&entered[2],1,11);
    require_prompt(!entered[1] && active[0]==1 && active[2]==1,12);
    int selected=777;require_prompt(platform_services_prompt_poll(queued,&selected)==0 && selected==777,13);
    platform_services_prompt_release(queued);require_prompt(!entered[1] && active[0]==1,14);
    AsyncPrompt* next=submit(owner,L'B');SetEvent(gates[0]);await_count(&exited[0],1,15);
    for(unsigned i=0;i<5000 && !entered[1];i++){(void)platform_services_prompt_poll(first,&selected);Sleep(1);}
    require_prompt(entered[1]==1 && platform_services_prompt_poll(first,&selected)==1 && selected==-1,16);
    platform_services_prompt_release(first);
    platform_services_prompt_owner_cancel(owner);require_prompt(!platform_services_prompt_start(owner,&next->source),17);
    platform_services_prompt_owner_close(owner);require_prompt(exited[1]==1 && !next->owner && next->done && !next->thread,18);
    selected=777;require_prompt(platform_services_prompt_poll(next,&selected)==2 && selected==777 && active[2]==1,19);platform_services_prompt_release(next);
    SetEvent(gates[2]);await_count(&exited[2],1,20);platform_services_prompt_owner_close(other);
    require_prompt(!independent->owner && independent->done && !independent->thread,21);platform_services_prompt_release(independent);
}
static void failed_prompt(void){
    PromptOwner* owner=fake_owner();InterlockedExchange(&fail_next,1);AsyncPrompt* request=submit(owner,L'A');
    require_prompt(WaitForSingleObject(request->thread,5000)==WAIT_OBJECT_0,34);int selected=777;
    require_prompt(platform_services_prompt_poll(request,&selected)==-1 && selected==777 && request->done && !request->thread,35);
    platform_services_prompt_release(request);require_prompt(!owner->count && !owner->first && !owner->active,36);platform_services_prompt_owner_close(owner);
}
static LRESULT CALLBACK observe_owner(HWND window,UINT message,WPARAM wp,LPARAM lp){
    if(message==WM_APP+73){NativeWindow* owner=(NativeWindow*)GetWindowLongPtrW(window,GWLP_USERDATA);
        require_prompt(owner && owner->closed && !owner->modal.call && IsWindow(window),22);InterlockedIncrement(&sent);return 0;}
    if(message==WM_DESTROY)require_prompt(sent==1 && exited[3]==1 && active[3]==0,23);
    return CallWindowProcW(prior_proc,window,message,wp,lp);
}
static int forbidden_repaint(void* context,const WindowModalTick* tick){(void)context;(void)tick;require_prompt(0,32);return -1;}
static void hidden_owner(void){
    WindowOptions options={0};memcpy(options.title,"Prompt hidden",13);options.title_length=13;options.width=64;options.height=64;options.flags=WINDOW_CLOSE_REQUESTS;
    NativeWindow* window=platform_window_open_options(&options);require_prompt(window!=NULL,24);
    prior_proc=(WNDPROC)SetWindowLongPtrW(window->window,GWLP_WNDPROC,(LONG_PTR)&observe_owner);require_prompt(prior_proc!=NULL,25);
    PromptOwner* owner=platform_window_prompt_owner(window,&platform_services_prompt_owner,&platform_services_prompt_owner_cancel,&platform_services_prompt_owner_close);
    require_prompt(owner!=NULL,26);AsyncPrompt* request=submit(owner,L'D');await_count(&entered[3],1,27);
    AsyncPrompt* queued_request=submit(owner,L'B');LONG entered_before=entered[1];
    WindowModalApi api=modal_api();require_prompt(window_modal_begin(&api,&window->modal,&modal_coordinator,window->window,&forbidden_repaint,window),33);
    (void)window_proc(window->window,WM_CLOSE,0,0);require_prompt(window->pending_close && !owner->closed && !window->modal.call,37);
    require_prompt(platform_window_close_decision(window,window->identity,window->pending_close,1)==1 && owner->closed && queued_request->done,38);
    HWND handle=window->window;(void)PostThreadMessageW(foreground,WM_APP+74,0,0);
    platform_window_close(window);
    require_prompt(sent==1 && exited[3]==1 && request->done && !request->thread && !request->owner && !IsWindow(handle),28);
    require_prompt(entered[1]==entered_before && !queued_request->owner && queued_request->done && !queued_request->thread,39);platform_services_prompt_release(queued_request);
    MSG queued;require_prompt(PeekMessageW(&queued,NULL,WM_APP+74,WM_APP+74,PM_REMOVE),29);
    int selected=777;require_prompt(platform_services_prompt_poll(request,&selected)==2 && selected==777,30);platform_services_prompt_release(request);
}
static void hidden_descendant(void){
    InterlockedExchange(&sent,0);InterlockedExchange(&entered[3],0);InterlockedExchange(&exited[3],0);
    WindowOptions options={0};memcpy(options.title,"Prompt tree",11);options.title_length=11;options.width=64;options.height=64;
    NativeWindow* parent=platform_window_open_options(&options);require_prompt(parent!=NULL,40);
    options.kind=WINDOW_DIALOG;NativeWindow* child=platform_window_open_options(&options);require_prompt(child!=NULL,41);
    (void)SetWindowLongPtrW(child->window,GWLP_HWNDPARENT,(LONG_PTR)parent->window);
    child->parent_window=parent->window;child->parent_identity=parent->identity;
    prior_proc=(WNDPROC)SetWindowLongPtrW(child->window,GWLP_WNDPROC,(LONG_PTR)&observe_owner);require_prompt(prior_proc!=NULL,42);
    PromptOwner* owner=platform_window_prompt_owner(child,&platform_services_prompt_owner,&platform_services_prompt_owner_cancel,&platform_services_prompt_owner_close);require_prompt(owner!=NULL,43);
    AsyncPrompt* request=submit(owner,L'D');await_count(&entered[3],1,44);
    AsyncPrompt* queued=submit(owner,L'B');LONG entered_before=entered[1];
    WindowModalApi api=modal_api();require_prompt(window_modal_begin(&api,&child->modal,&modal_coordinator,child->window,&forbidden_repaint,child),45);
    HWND child_handle=child->window;platform_window_close(parent);
    require_prompt(sent==1 && exited[3]==1 && request->done && !request->thread && !request->owner && !IsWindow(child_handle),46);
    require_prompt(child->closed && !child->window && !child->modal.call && queued->done && !queued->owner && entered[1]==entered_before,47);
    platform_window_close(child);platform_services_prompt_release(request);platform_services_prompt_release(queued);
}
int main(void){
    foreground=GetCurrentThreadId();async_show=&fake_prompt;
    for(unsigned i=0;i<4;i++){gates[i]=CreateEventW(NULL,TRUE,FALSE,NULL);require_prompt(gates[i]!=NULL,31);}
    fake_queue();failed_prompt();hidden_owner();hidden_descendant();for(unsigned i=0;i<4;i++)CloseHandle(gates[i]);
    puts("Async prompt STA/queue/cancel/hidden owner close passed");return 0;
}
