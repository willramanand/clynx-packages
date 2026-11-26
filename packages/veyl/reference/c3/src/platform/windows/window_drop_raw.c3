module platform::windows::raw @private;
import input;
struct FileDropStatus {uint abi,enabled;ulong window,session;uint error,reserved;}
alias FileDropEnableFn=fn int(NativeWindow* window,uint enabled,FileDropStatus* output);
alias FileDropQueryFn=fn int(NativeWindow* window,FileDropStatus* output);
alias FileDropFactFn=fn uint(uint field);
extern fn int file_drop_enable(NativeWindow* window,uint enabled,FileDropStatus* output) @cname("platform_window_file_drop_enable");
extern fn int file_drop_status(NativeWindow* window,FileDropStatus* output) @cname("platform_window_file_drop_status");
extern fn uint file_drop_fact(uint field) @cname("platform_window_file_drop_fact");
struct FileDropApi {FileDropEnableFn enable;FileDropQueryFn query;FileDropFactFn fact;}
FileDropApi file_drop_api={&file_drop_enable,&file_drop_status,&file_drop_fact};
fn bool verify_file_drop_abi()
{
    uint[9] expected={1,(uint)FileDropStatus::size,(uint)$reflect(FileDropStatus.window).offset,(uint)$reflect(FileDropStatus.error).offset,(uint)input::FilePaths::size,(uint)input::FilePathSpan::size,4096,32,65536};
    if(!file_drop_api.enable||!file_drop_api.query||!file_drop_api.fact)return false;
    foreach(i,value:expected)if(file_drop_api.fact((uint)i)!=value)return false;return true;
}
