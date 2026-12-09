// Private copied single-path and owned collection adapter; all HWND/worker ABI stays here.
module platform::window;
import platform::services @public,platform::desktop @public,platform::windows::services @public;
alias svc=module platform::services;alias native=module platform::windows::services;
struct NativePathRequest @private {uint kind;ushort* prompt,directory,suggested;void* owner;uint multiple;}
extern fn void* start_path(void* owner,NativePathRequest* request) @cname("platform_services_path_start");
extern fn int poll_native_path(void* request,ushort* output,uint capacity) @cname("platform_services_path_poll");
struct PendingPath @private {void* request;}
fn void release_path(void* value) @private
{PendingPath* pending=value;release_native_prompt(pending.request);mem::free(pending);}
fn bool? poll_path(void* value,svc::SinglePathSelection* output) @private
{
    PendingPath* pending=value;ushort[svc::PATH_LIMIT+1] path;
    int status=poll_native_path(pending.request,&path[0],(uint)path.len);
    if(!status)return false;
    if(status==2){*output={.state=svc::DialogState.CANCELLED};return true;}
    if(status==-2)return svc::CAPACITY~;
    if(status<0)return svc::NATIVE_FAILED~;
    svc::SinglePathSelection result={.state=svc::DialogState.ACCEPTED};native::copy_path(&path[0],&result.path)!;*output=result;return true;
}
fn platform::desktop::PathDialog? path_async(Window window,uint kind,svc::Label prompt,svc::Path directory,svc::Label suggested) @private
{
    control_window_ok(window)!;
    void* owner=prompt_owner(window.state,&create_prompt_owner,&cancel_prompt_owner,&close_prompt_owner);
    if(!owner)return svc::NATIVE_FAILED~;
    ushort[svc::LABEL_LIMIT+1] prompt16,suggested16;ushort[svc::PATH_LIMIT+1] directory16;
    native::wide(prompt.value()!,prompt16[..])!;native::wide(directory.value()!,directory16[..])!;native::wide(suggested.value()!,suggested16[..])!;
    NativePathRequest request={kind,&prompt16[0],&directory16[0],&suggested16[0],null,0};
    PendingPath* pending=mem::new(PendingPath);defer catch mem::free(pending);
    pending.request=start_path(owner,&request);if(!pending.request)return svc::NATIVE_FAILED~;
    return{pending,&poll_path,&release_path};
}
fn platform::desktop::PathDialog? choose_path_async(Window window,svc::OpenOptions options)
{if(options.multiple || (uint)options.kind>1)return svc::INVALID_OPTIONS~;return path_async(window,(uint)options.kind,options.prompt,{},{});}
fn platform::desktop::PathDialog? save_path_async(Window window,svc::SaveOptions options)
{return path_async(window,2,{},options.directory,options.suggested_name);}

extern fn int poll_native_paths(void* request,uint* count) @cname("platform_services_paths_poll");
extern fn int copy_native_paths(void* request,uint index,ushort* output,uint capacity) @cname("platform_services_paths_copy");
fn bool? poll_paths(void* value,svc::PathResults* registry,svc::PathsSelection* output) @private
{
    PendingPath* pending=value;uint count;int status=poll_native_paths(pending.request,&count);
    if(!status)return false;if(status==2){*output={.state=svc::DialogState.CANCELLED};return true;}
    if(status==-2)return svc::CAPACITY~;if(status<0)return svc::NATIVE_FAILED~;
    if((usz)count>usz::max/svc::Path::size)return svc::CAPACITY~;
    svc::Path[] staged=mem::new_array(svc::Path,count);defer mem::free(staged);
    ushort[svc::PATH_LIMIT+1] path;
    for(uint i=0;i<count;i++){
        status=copy_native_paths(pending.request,i,&path[0],(uint)path.len);
        if(status==-2)return svc::CAPACITY~;if(status!=1)return svc::NATIVE_FAILED~;
        native::copy_path(&path[0],&staged[i])!;
    }
    svc::Paths result=svc::adopt_paths(registry,&staged)!;
    *output={svc::DialogState.ACCEPTED,result.take()};return true;
}
fn platform::desktop::PathsDialog? choose_paths_async(Window window,svc::OpenOptions options)
{
    control_window_ok(window)!;if((uint)options.kind>1)return svc::INVALID_OPTIONS~;
    void* owner=prompt_owner(window.state,&create_prompt_owner,&cancel_prompt_owner,&close_prompt_owner);
    if(!owner)return svc::NATIVE_FAILED~;
    ushort[svc::LABEL_LIMIT+1] prompt16;native::wide(options.prompt.value()!,prompt16[..])!;
    NativePathRequest request={(uint)options.kind,&prompt16[0],null,null,null,options.multiple?3:2};
    PendingPath* pending=mem::new(PendingPath);defer catch mem::free(pending);
    pending.request=start_path(owner,&request);if(!pending.request)return svc::NATIVE_FAILED~;
    return{pending,&poll_paths,&release_path};
}

