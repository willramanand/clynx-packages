// Fake COM on real dedicated STAs; owned hidden HWND only. No user dialog,
// input injection, user filesystem access or OS setting changes.
#define _WIN32_WINNT 0x0A00
#include <stdio.h>
#include "../../../src/platform/windows/services/native/services_prompt.c"
#include "../../../src/platform/windows/native/window.c"
static DWORD foreground;static HANDLE gates[4];static volatile LONG entered[4],exited[4],active[4],sent;
static LONG dialogs_released,items_released,names_freed,fail_stage;static WNDPROC prior;
static void require_path(int yes,int code){if(!yes){fprintf(stderr,"ASYNC PATH FAILED: %d\n",code);exit(code);}}
static void await_path(volatile LONG* value,LONG count,int code){ULONGLONG until=GetTickCount64()+5000;while(*value<count && GetTickCount64()<until)Sleep(1);require_path(*value>=count,code);}
static IFileOpenDialogVtbl open_table;static IShellItemArrayVtbl results_table;static IFileOpenDialog fake_open={&open_table};static IShellItemArray fake_results={&results_table};static DWORD collection_count=40,current_item;static LONG arrays_released;
static IFileDialogVtbl dialog_table;static IShellItemVtbl item_table;
static IFileDialog fake_dialog={&dialog_table};static IShellItem fake_item={&item_table};
static ULONG STDMETHODCALLTYPE release_dialog(IFileDialog* self){(void)self;InterlockedIncrement(&dialogs_released);return 0;}
static ULONG STDMETHODCALLTYPE release_item(IShellItem* self){(void)self;InterlockedIncrement(&items_released);return 0;}
static HRESULT STDMETHODCALLTYPE set_options(IFileDialog* self,FILEOPENDIALOGOPTIONS flags){
    (void)self;require_path(current_prompt && current_prompt->path && flags==(FILEOPENDIALOGOPTIONS)(FOS_FILEMUSTEXIST|(current_prompt->path->source.kind==1?FOS_PICKFOLDERS:0)|(current_prompt->path->source.multiple&1?FOS_ALLOWMULTISELECT:0)),1);return fail_stage==1?E_FAIL:S_OK;
}
static HRESULT STDMETHODCALLTYPE set_label(IFileDialog* self,LPCWSTR text){(void)self;require_path(text && text[0]>=L'A' && text[0]<=L'D',2);return S_OK;}
static HRESULT STDMETHODCALLTYPE set_folder(IFileDialog* self,IShellItem* item){(void)self;require_path(item==&fake_item,3);return E_FAIL;/*best-effort hint*/}
static HRESULT STDMETHODCALLTYPE set_name(IFileDialog* self,LPCWSTR text){(void)self;require_path(!wcscmp(text,L"export.txt"),4);return E_FAIL;/*best-effort name*/}
static HRESULT STDMETHODCALLTYPE set_types(IFileDialog* self,UINT count,const COMDLG_FILTERSPEC* types){(void)self;require_path(count==1 && !wcscmp(types[0].pszName,L"All files") && !wcscmp(types[0].pszSpec,L"*.*"),5);return fail_stage==2?E_FAIL:S_OK;}
static HRESULT STDMETHODCALLTYPE get_result(IFileDialog* self,IShellItem** output){(void)self;if(fail_stage==3)return E_FAIL;*output=&fake_item;return S_OK;}
static HRESULT STDMETHODCALLTYPE get_name(IShellItem* self,SIGDN kind,LPWSTR* output){
    (void)self;require_path(kind==SIGDN_FILESYSPATH,6);if(fail_stage==4)return E_FAIL;
    if(fail_stage==7 && current_item==39){*output=CoTaskMemAlloc(4098*sizeof(wchar_t));require_path(*output!=NULL,60);for(unsigned i=0;i<4097;i++)(*output)[i]=L'a';(*output)[4097]=0;return S_OK;}
    const wchar_t* text=L"C:\\Copied\\\x00e9.txt";wchar_t indexed[64];if(current_prompt->path->source.multiple&2){swprintf_s(indexed,64,L"C:\\Copied\\%02lu-\x00e9.txt",(unsigned long)current_item);text=indexed;}size_t bytes=(wcslen(text)+1)*sizeof(wchar_t);*output=CoTaskMemAlloc(bytes);require_path(*output!=NULL,7);memcpy(*output,text,bytes);return S_OK;
}
static HRESULT WINAPI create_dialog(REFCLSID cls,LPUNKNOWN outer,DWORD context,REFIID iid,LPVOID* output){
    require_path(!outer && context==CLSCTX_ALL && GetCurrentThreadId()!=foreground,8);APTTYPE type;APTTYPEQUALIFIER qualifier;
    require_path(SUCCEEDED(CoGetApartmentType(&type,&qualifier)) && (type==APTTYPE_STA || type==APTTYPE_MAINSTA),9);
    int save=current_prompt->path->source.kind==2;
    require_path(IsEqualCLSID(cls,save?&CLSID_FileSaveDialog:&CLSID_FileOpenDialog) && IsEqualIID(iid,save?&IID_IFileSaveDialog:&IID_IFileOpenDialog),10);*output=current_prompt->path->source.multiple&2?(void*)&fake_open:(void*)&fake_dialog;return S_OK;
}
static HRESULT WINAPI parse_folder(PCWSTR name,IBindCtx* bind,REFIID iid,void** output){require_path(!wcscmp(name,L"C:\\Copied") && !bind && IsEqualIID(iid,&IID_IShellItem),11);*output=&fake_item;return S_OK;}
static DWORD WINAPI full_path_hint(LPCWSTR input,DWORD count,LPWSTR output,LPWSTR* part){require_path(!wcscmp(input,L"relative") && count==4097 && !part,12);wcscpy_s(output,count,L"C:\\Copied");return 9;}
static DWORD WINAPI attributes_hint(LPCWSTR input){require_path(!wcscmp(input,L"C:\\Copied"),13);return FILE_ATTRIBUTE_DIRECTORY;}
static void WINAPI free_name(LPVOID name){InterlockedIncrement(&names_freed);CoTaskMemFree(name);}
static HRESULT STDMETHODCALLTYPE show_dialog(IFileDialog* self,HWND owner){
    (void)self;require_path(owner==current_prompt->path->source.owner,14);
    if(current_prompt->path->source.kind==2)return S_OK;
    unsigned index=(unsigned)(current_prompt->path->prompt[0]-L'A');require_path(index<4,15);
    InterlockedIncrement(&active[index]);InterlockedIncrement(&entered[index]);ULONGLONG until=GetTickCount64()+5000;
    while(!internally_cancelled() && WaitForSingleObject(gates[index],0)!=WAIT_OBJECT_0 && GetTickCount64()<until)Sleep(1);
    require_path(GetTickCount64()<until,16);
    if(index==3){require_path(internally_cancelled(),17);(void)SendMessageW(owner,WM_APP+79,0,0);}
    InterlockedDecrement(&active[index]);InterlockedIncrement(&exited[index]);return internally_cancelled()?HRESULT_FROM_WIN32(ERROR_CANCELLED):S_OK;
}
static int show_prompt(const ServicePrompt* source,int* selected){
    require_path(source->message[0]==L'A' && source->buttons[0].label[0]==L'G',18);
    InterlockedIncrement(&active[0]);InterlockedIncrement(&entered[0]);ULONGLONG until=GetTickCount64()+5000;
    while(!internally_cancelled() && WaitForSingleObject(gates[0],0)!=WAIT_OBJECT_0 && GetTickCount64()<until)Sleep(1);
    require_path(GetTickCount64()<until,19);InterlockedDecrement(&active[0]);InterlockedIncrement(&exited[0]);*selected=-1;return S_OK;
}
static PromptOwner* owner_fixture(void){PromptOwner* owner=calloc(1,sizeof(*owner));require_path(owner!=NULL,20);owner->window=(HWND)(uintptr_t)1;owner->thread=foreground;return owner;}
static AsyncPrompt* submit_path(PromptOwner* owner,wchar_t label,uint32_t kind){
    wchar_t prompt[2]={label,0},directory[9]=L"relative",suggested[11]=L"export.txt";
    ServicePathRequest source={kind,prompt,directory,suggested,NULL,0};AsyncPrompt* request=platform_services_path_start(owner,&source);
    prompt[0]=L'X';directory[0]=L'X';suggested[0]=L'X';require_path(request!=NULL,21);return request;
}
static void mixed_queue(void){
    PromptOwner* owner=owner_fixture();PromptOwner* independent=owner_fixture();ServiceButton button={2,L"Go"};ServicePrompt source={0,1,L"A",NULL,&button,NULL};
    AsyncPrompt* prompt=platform_services_prompt_start(owner,&source);require_path(prompt!=NULL,22);await_path(&entered[0],1,23);
    AsyncPrompt* queued=submit_path(owner,L'B',0);AsyncPrompt* other=submit_path(independent,L'C',1);await_path(&entered[2],1,24);
    require_path(!entered[1] && active[0]==1 && active[2]==1 && queued->path->prompt[0]==L'B',25);
    platform_services_prompt_release(queued);require_path(!entered[1] && active[0]==1,26);
    AsyncPrompt* next=submit_path(owner,L'B',0);SetEvent(gates[0]);await_path(&exited[0],1,27);int selected;
    for(unsigned i=0;i<5000 && !entered[1];i++){(void)platform_services_prompt_poll(prompt,&selected);Sleep(1);}require_path(entered[1]==1,28);
    platform_services_prompt_release(prompt);platform_services_prompt_owner_close(owner);
    wchar_t output[4097]=L"untouched";require_path(!next->owner && !next->thread && next->done && platform_services_path_poll(next,output,4097)==2 && !wcscmp(output,L"untouched"),29);platform_services_prompt_release(next);
    SetEvent(gates[2]);await_path(&exited[2],1,30);require_path(WaitForSingleObject(other->thread,5000)==WAIT_OBJECT_0 && platform_services_path_poll(other,output,4097)==1 && !wcscmp(output,L"C:\\Copied\\\x00e9.txt"),31);
    platform_services_prompt_owner_close(independent);platform_services_prompt_release(other);
}
static void save_and_failures(void){
    PromptOwner* owner=owner_fixture();AsyncPrompt* save=submit_path(owner,L'A',2);require_path(WaitForSingleObject(save->thread,5000)==WAIT_OBJECT_0,32);
    wchar_t output[4097]=L"untouched";require_path(platform_services_path_poll(save,output,2)==-2 && !wcscmp(output,L"untouched"),33);
    require_path(platform_services_path_poll(save,output,4097)==1 && !wcscmp(output,L"C:\\Copied\\\x00e9.txt"),34);platform_services_prompt_release(save);
    for(LONG stage=1;stage<=4;stage++){
        fail_stage=stage;AsyncPrompt* failed=submit_path(owner,L'A',stage==2?2:0);require_path(WaitForSingleObject(failed->thread,5000)==WAIT_OBJECT_0,35);
        wcscpy_s(output,4097,L"untouched");require_path(platform_services_path_poll(failed,output,4097)==-1 && !wcscmp(output,L"untouched"),36);platform_services_prompt_release(failed);
    }
    fail_stage=0;platform_services_prompt_owner_close(owner);require_path(dialogs_released==7 && items_released==5 && names_freed==2,37);
}

static ULONG STDMETHODCALLTYPE release_results(IShellItemArray* self){(void)self;InterlockedIncrement(&arrays_released);return 0;}
static HRESULT STDMETHODCALLTYPE get_results(IFileOpenDialog* self,IShellItemArray** output){(void)self;*output=&fake_results;return S_OK;}
static HRESULT STDMETHODCALLTYPE get_count(IShellItemArray* self,DWORD* count){(void)self;*count=collection_count;return S_OK;}
static HRESULT STDMETHODCALLTYPE get_at(IShellItemArray* self,DWORD index,IShellItem** output){(void)self;current_item=index;if(fail_stage==6 && index==39)return E_FAIL;*output=&fake_item;return S_OK;}
static void multiple_paths(void){
    memcpy(&open_table,&dialog_table,sizeof(dialog_table));open_table.GetResults=&get_results;
    results_table.Release=&release_results;results_table.GetCount=&get_count;results_table.GetItemAt=&get_at;
    PromptOwner* owner=owner_fixture();uint32_t count=777;wchar_t output[4097]=L"untouched";
    for(unsigned scenario=0;scenario<5;scenario++){
        collection_count=scenario==2?0:40;fail_stage=scenario==3?6:scenario==4?7:0;
        ServicePathRequest source={0,L"A",NULL,NULL,NULL,scenario==1?2:3};
        AsyncPrompt* request=platform_services_path_start(owner,&source);require_path(request!=NULL,61);
        require_path(WaitForSingleObject(request->thread,5000)==WAIT_OBJECT_0,62);
        count=777;int status=platform_services_paths_poll(request,&count);
        if(scenario<2){
            require_path(status==1 && count==40,63);
            require_path(platform_services_paths_copy(request,39,output,2)==-2 && !wcscmp(output,L"untouched"),64);
            require_path(platform_services_paths_copy(request,39,output,4097)==1 && !wcscmp(output,L"C:\\Copied\\39-\x00e9.txt"),65);
            wcscpy_s(output,4097,L"untouched");
        }else require_path(status==(scenario==2?2:scenario==3?-1:-2) && count==777 && !wcscmp(output,L"untouched"),66);
        platform_services_prompt_release(request);
    }
    require_path(arrays_released==5,67);fail_stage=0;platform_services_prompt_owner_close(owner);
}

static LRESULT CALLBACK observe(HWND window,UINT message,WPARAM wp,LPARAM lp){
    if(message==WM_APP+79){NativeWindow* value=(NativeWindow*)GetWindowLongPtrW(window,GWLP_USERDATA);require_path(value && value->closed && !value->modal.call && IsWindow(window),38);InterlockedIncrement(&sent);return 0;}
    if(message==WM_DESTROY)require_path(sent==1 && exited[3]==1 && !active[3],39);return CallWindowProcW(prior,window,message,wp,lp);
}
static void hidden_descendant(void){
    WindowOptions options={0};memcpy(options.title,"Paths hidden",12);options.title_length=12;options.width=64;options.height=64;
    NativeWindow* parent=platform_window_open_options(&options);require_path(parent!=NULL,40);options.kind=WINDOW_DIALOG;
    NativeWindow* child=platform_window_open_options(&options);require_path(child!=NULL,41);
    (void)SetWindowLongPtrW(child->window,GWLP_HWNDPARENT,(LONG_PTR)parent->window);child->parent_window=parent->window;child->parent_identity=parent->identity;
    prior=(WNDPROC)SetWindowLongPtrW(child->window,GWLP_WNDPROC,(LONG_PTR)&observe);require_path(prior!=NULL,42);
    PromptOwner* owner=platform_window_prompt_owner(child,&platform_services_prompt_owner,&platform_services_prompt_owner_cancel,&platform_services_prompt_owner_close);require_path(owner!=NULL,43);
    AsyncPrompt* path=submit_path(owner,L'D',1);await_path(&entered[3],1,44);AsyncPrompt* queued=submit_path(owner,L'B',0);LONG before=entered[1];
    HWND handle=child->window;(void)PostThreadMessageW(foreground,WM_APP+80,0,0);platform_window_close(parent);
    require_path(sent==1 && exited[3]==1 && !IsWindow(handle) && child->closed && !child->window && path->done && !path->thread && !path->owner,45);
    require_path(queued->done && !queued->owner && !queued->thread && entered[1]==before,46);MSG pending;require_path(PeekMessageW(&pending,NULL,WM_APP+80,WM_APP+80,PM_REMOVE),47);
    platform_window_close(child);platform_services_prompt_release(path);platform_services_prompt_release(queued);
}
int main(void){
    foreground=GetCurrentThreadId();dialog_table.Release=&release_dialog;dialog_table.SetOptions=&set_options;dialog_table.SetOkButtonLabel=&set_label;
    dialog_table.SetFolder=&set_folder;dialog_table.SetFileName=&set_name;dialog_table.SetFileTypes=&set_types;dialog_table.GetResult=&get_result;dialog_table.Show=&show_dialog;
    item_table.Release=&release_item;item_table.GetDisplayName=&get_name;path_api=(PathApi){&create_dialog,&parse_folder,&full_path_hint,&attributes_hint,&free_name};async_show=&show_prompt;
    for(unsigned i=0;i<4;i++){gates[i]=CreateEventW(NULL,TRUE,FALSE,NULL);require_path(gates[i]!=NULL,48);}
    mixed_queue();save_and_failures();multiple_paths();hidden_descendant();for(unsigned i=0;i<4;i++)CloseHandle(gates[i]);puts("Async paths fake COM/shared FIFO/STA/cancel/join checks passed");return 0;
}
