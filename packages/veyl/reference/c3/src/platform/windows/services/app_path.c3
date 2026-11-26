// GPUI Windows platform.rs:979-981 returns std::env::current_exe().
// Zed f0d896f2c18a543335eb155f729d36b624695591, Apache-2.0.
// Native module identities remain private; the query never opens the path.
module platform::windows::services @private;
alias ModulePathFn=fn uint(void* image,ushort* output,uint capacity);
extern fn uint native_module_path(void* image,ushort* output,uint capacity) @cname("GetModuleFileNameW");
ModulePathFn module_path_api=&native_module_path;

module platform::services::backend @private;
import platform::services @public,platform::windows::services @public;
alias svc=module platform::services;
alias win=module platform::windows::services;
fn svc::Path? app_path() @noinline
{
    ushort[svc::PATH_LIMIT+1] words;
    uint count=win::module_path_api(null,&words[0],(uint)words.len);
    if (!count) return svc::NATIVE_FAILED~;
    if (count>=words.len) return svc::CAPACITY~;
    // Admit only the reported non-NUL path, never uninitialized/native tails.
    for (uint i=0;i<count;i++) if (!words[i]) return svc::NATIVE_FAILED~;
    words[count]=0;
    svc::Path result; win::copy_path(&words[0],&result)!;
    return result;
}
