// Only native process-path reads and pure Unicode conversions use real APIs.
module native_application_path_checks;
import application_path_checks,platform::services,platform::windows::services @public,std::io;
alias checks=module application_path_checks;
alias svc=module platform::services;
alias win=module platform::windows::services;
enum Mode { NORMAL, ZERO, TRUNCATED, OVERSIZE, INVALID_UTF16, UTF8_CAPACITY, EMBEDDED_NUL, REENTER, EXACT_LIMIT }
Mode mode; uint calls; svc::Context* current;
fn uint query(void* image,ushort* output,uint capacity)
{
    calls++;
    checks::check(!image && capacity==svc::PATH_LIMIT+1,"Query requests current executable with bounded native output");
    if (mode==Mode.ZERO) return 0;
    if (mode==Mode.TRUNCATED) return capacity;
    if (mode==Mode.OVERSIZE) return capacity+1;
    if (mode==Mode.INVALID_UTF16) { output[0]=0xd800; return 1; }
    if (mode==Mode.UTF8_CAPACITY) { for(uint i=0;i<2049;i++)output[i]=0x4e00; return 2049; }
    if (mode==Mode.EMBEDDED_NUL) { output[0]='a';output[1]=0;output[2]='b';return 3; }
    if (mode==Mode.EXACT_LIMIT) { for(uint i=0;i<svc::PATH_LIMIT;i++)output[i]='a'; return svc::PATH_LIMIT; }
    if (mode==Mode.REENTER) checks::check(checks::@fault_is(current.app_path(),svc::BUSY),"Native reentry cannot bypass Context busy guard");
    ushort[15] path={'C',':','\\',0x4e00,0xd83d,0xde80,'\\','a','p','p','.','e','x','e',0};
    for(uint i=0;i<14;i++)output[i]=path[i]; return 14;
}
fn void run()
{
    win::ModulePathFn real=win::module_path_api; defer win::module_path_api=real;
    svc::Context context; context.init()!!; defer context.dispose(); current=&context;
    svc::Path actual=context.app_path()!!;
    checks::check(actual.value()!!.len>0,"Actual GetModuleFileNameW supplies current executable without opening external files");
    win::module_path_api=&query;
    svc::Path copied=context.app_path()!!;
    checks::check(copied.value()!!=="C:\\一🚀\\app.exe","Native UTF16 path becomes copied strict UTF8 including surrogate pair");
    for(uint i=1;i<=(uint)Mode.EMBEDDED_NUL;i++)
    {
        mode=(Mode)i; fault expected=(mode==Mode.TRUNCATED || mode==Mode.OVERSIZE || mode==Mode.UTF8_CAPACITY) ? svc::CAPACITY : svc::NATIVE_FAILED;
        checks::check(checks::@fault_is(context.app_path(),expected) && !context.busy,"Native failure/truncation/malformed/UTF8 capacity restores Context guard");
        checks::check(copied.value()!!=="C:\\一🚀\\app.exe","Later native failure leaves prior copied path intact");
    }
    mode=Mode.REENTER; (void)context.app_path()!!;
    mode=Mode.EXACT_LIMIT; svc::Path edge=context.app_path()!!;
    checks::check(edge.length==svc::PATH_LIMIT && edge.value()!!.len==svc::PATH_LIMIT,"Exact UTF8 path capacity succeeds without requiring room for a public terminator");
    mode=Mode.NORMAL; win::module_path_api=real; checks::run();
    io::printn("Windows application path passed: actual current executable, strict Unicode, truncation/capacity failures and reentry");
}
