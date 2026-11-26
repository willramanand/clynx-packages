// Open/save paths adapted from of pinned GPUI Windows platform.rs file_open/save_dialog.
// Zed Industries, Apache-2.0. Shared explicit owner FIFO/STA adapter is original.
#pragma once
#include <shobjidl.h>
typedef HRESULT (WINAPI *PathCreate)(REFCLSID,LPUNKNOWN,DWORD,REFIID,LPVOID*);
typedef HRESULT (WINAPI *PathItem)(PCWSTR,IBindCtx*,REFIID,void**);
typedef struct PathApi {
    PathCreate create;PathItem item;
    DWORD (WINAPI *full)(LPCWSTR,DWORD,LPWSTR,LPWSTR*);
    DWORD (WINAPI *attributes)(LPCWSTR);
    void (WINAPI *free)(LPVOID);
} PathApi;
static HRESULT WINAPI path_create(REFCLSID cls,LPUNKNOWN outer,DWORD context,REFIID iid,LPVOID* output){return CoCreateInstance(cls,outer,context,iid,output);}
static HRESULT WINAPI path_item(PCWSTR name,IBindCtx* bind,REFIID iid,void** output){return SHCreateItemFromParsingName(name,bind,iid,output);}
static DWORD WINAPI path_full(LPCWSTR name,DWORD count,LPWSTR output,LPWSTR* part){return GetFullPathNameW(name,count,output,part);}
static DWORD WINAPI path_attributes(LPCWSTR name){return GetFileAttributesW(name);}
static void WINAPI path_free(LPVOID value){CoTaskMemFree(value);}
static PathApi path_api={&path_create,&path_item,&path_full,&path_attributes,&path_free};
static int native_path_show(AsyncPrompt* request){
    AsyncPath* path=request->path;IFileDialog* dialog=NULL;IShellItem* folder=NULL;IShellItem* result=NULL;PWSTR name=NULL;IShellItemArray* results=NULL;
    HRESULT status=path_api.create(path->source.kind==2?&CLSID_FileSaveDialog:&CLSID_FileOpenDialog,NULL,CLSCTX_ALL,
        path->source.kind==2?&IID_IFileSaveDialog:&IID_IFileOpenDialog,(void**)&dialog);
    if(FAILED(status) || !dialog){if(SUCCEEDED(status))status=E_FAIL;goto cleanup;}
    if(path->source.kind<2){
        FILEOPENDIALOGOPTIONS flags=FOS_FILEMUSTEXIST;
        if(path->source.kind==1)flags|=FOS_PICKFOLDERS;
        if(path->source.multiple&1)flags|=FOS_ALLOWMULTISELECT;
        status=IFileDialog_SetOptions(dialog,flags);if(FAILED(status))goto cleanup;
        if(path->prompt[0]){status=IFileDialog_SetOkButtonLabel(dialog,path->prompt);if(FAILED(status))goto cleanup;}
    }else{
        if(path->directory[0]){
            wchar_t full[4097];DWORD length=path_api.full(path->directory,4097,full,NULL);
            DWORD attrs=length && length<4097?path_api.attributes(full):INVALID_FILE_ATTRIBUTES;
            // As pinned source, an invalid directory is a best-effort hint.
            if(length && length<4097 && attrs!=INVALID_FILE_ATTRIBUTES && (attrs&FILE_ATTRIBUTE_DIRECTORY)){
                status=path_api.item(full,NULL,&IID_IShellItem,(void**)&folder);if(FAILED(status) || !folder){if(SUCCEEDED(status))status=E_FAIL;goto cleanup;}
                (void)IFileDialog_SetFolder(dialog,folder);
            }
        }
        if(path->suggested[0])(void)IFileDialog_SetFileName(dialog,path->suggested);
        COMDLG_FILTERSPEC filter={L"All files",L"*.*"};
        status=IFileDialog_SetFileTypes(dialog,1,&filter);if(FAILED(status))goto cleanup;
    }
    if(internally_cancelled()){status=HRESULT_FROM_WIN32(ERROR_CANCELLED);goto cleanup;}
    status=IFileDialog_Show(dialog,path->source.owner);if(FAILED(status))goto cleanup;
    if(path->source.multiple&2){
        status=IFileOpenDialog_GetResults((IFileOpenDialog*)dialog,&results);
        if(FAILED(status) || !results){if(SUCCEEDED(status))status=E_FAIL;goto cleanup;}
        DWORD count=0;status=IShellItemArray_GetCount(results,&count);if(FAILED(status))goto cleanup;
        if(!count)goto cleanup;
        if((size_t)count>SIZE_MAX/sizeof(wchar_t*)){status=HRESULT_FROM_WIN32(ERROR_INSUFFICIENT_BUFFER);goto cleanup;}
        path->results=calloc(count,sizeof(wchar_t*));if(!path->results){status=E_OUTOFMEMORY;goto cleanup;}path->result_count=count;
        for(DWORD i=0;i<count;i++){
            status=IShellItemArray_GetItemAt(results,i,&result);
            if(FAILED(status) || !result){if(SUCCEEDED(status))status=E_FAIL;goto cleanup;}
            status=IShellItem_GetDisplayName(result,SIGDN_FILESYSPATH,&name);
            if(FAILED(status) || !name){if(SUCCEEDED(status))status=E_FAIL;goto cleanup;}
            size_t length=wcsnlen(name,4097);
            if(!length || length>=4097){status=length?HRESULT_FROM_WIN32(ERROR_INSUFFICIENT_BUFFER):E_FAIL;goto cleanup;}
            path->results[i]=malloc((length+1)*sizeof(wchar_t));if(!path->results[i]){status=E_OUTOFMEMORY;goto cleanup;}
            memcpy(path->results[i],name,(length+1)*sizeof(wchar_t));
            path_api.free(name);name=NULL;IShellItem_Release(result);result=NULL;
        }
        goto cleanup;
    }
    // Single-path API preserves its GetResult behavior.
    status=IFileDialog_GetResult(dialog,&result);if(FAILED(status) || !result){if(SUCCEEDED(status))status=E_FAIL;goto cleanup;}
    status=IShellItem_GetDisplayName(result,SIGDN_FILESYSPATH,&name);if(FAILED(status) || !name){if(SUCCEEDED(status))status=E_FAIL;goto cleanup;}
    size_t length=wcsnlen(name,4097);
    if(!length || length>=4097){status=length?HRESULT_FROM_WIN32(ERROR_INSUFFICIENT_BUFFER):E_FAIL;goto cleanup;}
    memcpy(path->result,name,(length+1)*sizeof(wchar_t));
cleanup:
    if(FAILED(status) && path->results){
        for(uint32_t i=0;i<path->result_count;i++)free(path->results[i]);free(path->results);path->results=NULL;path->result_count=0;
    }
    if(results)IShellItemArray_Release(results);
    if(name)path_api.free(name);
    if(result)IShellItem_Release(result);
    if(folder)IShellItem_Release(folder);
    if(dialog)IFileDialog_Release(dialog);
    return status;
}
typedef int (*PathShow)(AsyncPrompt*);
static PathShow async_path_show=&native_path_show;
