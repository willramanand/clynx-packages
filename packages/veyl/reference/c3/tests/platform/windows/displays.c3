// Headless read-only enumeration and fake native failure evidence. No native
// windows, surfaces, input, clipboard or DPI-awareness mutation.
module native_display_checks;
import platform::displays @public, platform::windows::displays @public, display_checks, std::io;
alias displays=module platform::displays;
alias win=module platform::windows::displays;
alias checks=module display_checks;
extern fn uint displays_c_fact(uint index);
enum Failure { NONE, ENUMERATE, AFTER, INFO, SCALE, UTF8_SIZE, UTF8_WRITE, UNTERMINATED, BAD_UTF16, BAD_SCALE, CONTEXT, AWARENESS, NO_PRIMARY, TWO_PRIMARY, BAD_RECT, BAD_WORK, DUPLICATE_NAME }
Failure failure;
uint monitor_count,visits,info_calls,scale_calls;
int awareness;
bool ignore_stop;
fn void abi()
{
    uint[39] expected={win::NativeRect::size,win::NativeRect::alignment,$reflect(win::NativeRect.right).offset,$reflect(win::NativeRect.bottom).offset,
        win::NativeMonitor::size,win::NativeMonitor::alignment,$reflect(win::NativeMonitor.size).offset,$reflect(win::NativeMonitor.bounds).offset,
        $reflect(win::NativeMonitor.work).offset,$reflect(win::NativeMonitor.flags).offset,$reflect(win::NativeMonitor.name).offset,ushort::size*32,
        void*::size,void*::size,iptr::size,win::EnumCallback::size,win::PRIMARY,win::UTF8,win::STRICT_UTF16,
        uint::max,0,1,2,100,120,125,140,150,160,175,180,200,225,250,300,350,400,450,500};
    foreach (i,value : expected) checks::check(displays_c_fact((uint)i)==value,"Copied private monitor ABI agrees with independent pinned SDK facts");
    checks::check(displays_c_fact((uint)expected.len)==uint::max,"All independent display facts are accounted for");
}
fn int enumerate(void* dc,win::NativeRect* clip,win::EnumCallback callback,iptr context)
{
    checks::check(!dc && !clip,"Monitor enumeration uses only read-only whole-desktop queries");
    if (failure==Failure.ENUMERATE) return 0;
    for (uint i=0;i<monitor_count;i++)
    {
        visits++;
        int status=callback((void*)(uptr)(i+1),null,null,context);
        if (!status && !ignore_stop) return 0;
    }
    return failure==Failure.AFTER ? 0 : 1;
}
fn int info(void* monitor,win::NativeMonitor* output)
{
    info_calls++;
    uint index=(uint)(uptr)monitor-1;
    checks::check(output.size==win::NativeMonitor::size,"Native adapter initializes MONITORINFOEXW.cbSize before query");
    if (failure==Failure.INFO && index==1) return 0;
    int left=(int)index*1920;
    if (index==1) left=-1920;
    output.bounds={left,0,left+1920,1080}; output.work={left,0,left+1920,1040};
    output.flags=index==0 ? win::PRIMARY : 0;
    if (failure==Failure.NO_PRIMARY) output.flags=0;
    if (failure==Failure.TWO_PRIMARY) output.flags=win::PRIMARY;
    uint label=failure==Failure.DUPLICATE_NAME ? 0 : index;
    output.name[0]='D'; output.name[1]=(ushort)('0'+label/10); output.name[2]=(ushort)('0'+label%10);
    if (failure==Failure.UNTERMINATED) foreach (&unit : output.name) *unit='X';
    if (failure==Failure.BAD_UTF16) { output.name[0]=0xd800; output.name[1]=0; }
    if (failure==Failure.BAD_RECT) output.bounds.right=output.bounds.left;
    if (failure==Failure.BAD_WORK) output.work.left=output.bounds.left-1;
    return 1;
}
fn int scale(void* monitor,uint* output)
{
    scale_calls++;
    // Deliberately return a plausible fallback value alongside failure.
    *output=(uint)(uptr)monitor==1 ? 100 : 150;
    if (failure==Failure.BAD_SCALE) *output=101;
    return failure==Failure.SCALE ? -2147467259 : 0;
}
fn void* context() => failure==Failure.CONTEXT ? null : (void*)(uptr)1;
fn int read_awareness(void* token) => failure==Failure.AWARENESS ? -1 : awareness;
fn int utf8(uint codepage,uint flags,ushort* source,int length,char* output,int capacity,char* fallback,int* replaced)
{
    if ((failure==Failure.UTF8_SIZE && !output) || (failure==Failure.UTF8_WRITE && output)) return 0;
    return win::to_utf8(codepage,flags,source,length,output,capacity,fallback,replaced);
}
fn void reset(Failure selected=Failure.NONE)
{
    failure=selected; monitor_count=2; visits=info_calls=scale_calls=0; awareness=2; ignore_stop=false;
}
fn void fake_native()
{
    win::Api original=win::api; defer win::api=original;
    win::api={&enumerate,&info,&scale,&context,&read_awareness,&utf8};
    reset(); Snapshot output; displays::capture(&output)!!;
    checks::check(output.count()!!==2 && output.awareness==DpiAwareness.PER_MONITOR && output.entries[1].bounds.x==-1920 &&
        output.entries[1].preferred_scale()!!==1.5f && visits==2 && scale_calls==2,"Native fake path copies current-awareness monitor geometry and preferred scale");
    ulong identity=output.identity; Info before=output.entries[1];
    Failure[12] native_failures={Failure.ENUMERATE,Failure.AFTER,Failure.INFO,Failure.SCALE,Failure.UTF8_SIZE,Failure.UTF8_WRITE,
        Failure.UNTERMINATED,Failure.BAD_UTF16,Failure.BAD_SCALE,Failure.CONTEXT,Failure.AWARENESS,Failure.BAD_RECT};
    foreach (selected : native_failures)
    {
        reset(selected);
        checks::check(checks::@fault_is(displays::capture(&output),displays::PLATFORM_FAILED) && output.identity==identity &&
            output.entries[1].bounds.x==before.bounds.x && output.entries[1].name_storage[0]==before.name_storage[0],
            "Every native/UTF16/scale/awareness failure leaves old caller snapshot unchanged");
    }
    reset(Failure.BAD_WORK);
    checks::check(checks::@fault_is(displays::capture(&output),displays::PLATFORM_FAILED) && output.identity==identity,"Invalid native work area cannot publish");
    Failure[3] malformed={Failure.NO_PRIMARY,Failure.TWO_PRIMARY,Failure.DUPLICATE_NAME};
    foreach (selected : malformed)
    {
        reset(selected); checks::check(checks::@fault_is(displays::capture(&output),displays::INVALID_SNAPSHOT) && output.identity==identity,
            "Missing/duplicate primary or duplicate names reject the complete native stage");
    }
    reset(); monitor_count=65; ignore_stop=true;
    checks::check(checks::@fault_is(displays::capture(&output),displays::CAPACITY) && output.identity==identity && visits==65 && info_calls==64,
        "Ignored callback stop cannot hide a latched65th-monitor capacity failure");
    reset(); monitor_count=64; displays::capture(&output)!!;
    checks::check(output.count()!!==64,"All64 native monitor records publish together");
    for (int mode=0;mode<=2;mode++)
    {
        reset(); awareness=mode; displays::capture(&output)!!;
        checks::check((int)output.awareness==mode,"All supported caller awareness modes are copied explicitly");
    }
    reset(); monitor_count=0; displays::capture(&output)!!;
    checks::check(!output.count()!! && checks::@fault_is(output.primary(),displays::NO_PRIMARY),"Zero-monitor native success remains distinct from enum failure");
    win::Api missing=win::api; missing.scale=null;
    checks::check(checks::@fault_is(win::query(&output,&missing),displays::UNAVAILABLE),"Unavailable native function table fails without calls");
    reset();
}
struct Oracle { win::NativeMonitor[displays::LIMIT] monitors; uint[displays::LIMIT] scales; uint length; bool failed; }
fn int oracle_monitor(void* monitor,void* dc,win::NativeRect* rectangle,iptr context)
{
    Oracle* oracle=(Oracle*)context;
    if (oracle.length==displays::LIMIT) { oracle.failed=true; return 0; }
    win::NativeMonitor native={.size=win::NativeMonitor::size}; uint scale_value;
    if (!win::get_monitor(monitor,&native) || win::get_scale(monitor,&scale_value)<0) { oracle.failed=true; return 0; }
    oracle.monitors[oracle.length]=native; oracle.scales[oracle.length++]=scale_value; return 1;
}
fn bool same_rect(Rect copied,win::NativeRect native)
    => copied.x==native.left && copied.y==native.top && (long)copied.width==(long)native.right-native.left && (long)copied.height==(long)native.bottom-native.top;
fn void native_readonly()
{
    void* before=win::get_context(); int awareness_before=win::get_awareness(before);
    Snapshot* captured=mem::new(Snapshot); defer mem::free(captured);
    displays::capture(captured)!!;
    checks::check(win::get_context()==before && win::get_awareness(win::get_context())==awareness_before && (int)captured.awareness==awareness_before,
        "Real display capture preserves caller DPI-awareness context and copies its mode");
    Oracle* oracle=mem::new(Oracle); defer mem::free(oracle);
    checks::check(win::enum_monitors(null,null,&oracle_monitor,(iptr)oracle)!=0 && !oracle.failed && captured.length==oracle.length,
        "Real headless snapshot count agrees with independent monitor enumeration");
    for (uint i=0;i<oracle.length;i++)
    {
        win::NativeMonitor* native=&oracle.monitors[i];
        uint length=0; while (length<32 && native.name[length]) length++;
        char[displays::NAME_LIMIT] name;
        int written=win::to_utf8(win::UTF8,win::STRICT_UTF16,&native.name[0],(int)length,&name[0],displays::NAME_LIMIT,null,null);
        checks::check(written>0,"Independent real monitor name converts strictly");
        bool found=false;
        for (uint j=0;j<captured.length;j++)
        {
            Info copied=captured.info(captured.id(j)!!)!!;
            char[displays::NAME_LIMIT] copied_name; uint count=copied.copy_name(copied_name[..])!!;
            if (count!=(uint)written || (String)copied_name[:count]!=(String)name[:written]) continue;
            found=true;
            checks::check(same_rect(copied.bounds,native.bounds) && same_rect(copied.work_area,native.work) &&
                copied.primary==((native.flags&win::PRIMARY)!=0) && copied.preferred_scale_percent==oracle.scales[i],
                "Real copied bounds/work/primary/resource-scale agree with independent native monitor queries");
        }
        checks::check(found,"Every real monitor name maps to one copied snapshot record");
    }
    Snapshot* second=mem::new(Snapshot); defer mem::free(second);
    displays::capture(second)!!;
    checks::check(second.identity!=captured.identity,"Repeated real reads use distinct snapshot domains");
    if (captured.length) checks::check(checks::@fault_is(second.info(captured.id(0)!!),displays::STALE_DISPLAY),"An old real snapshot ID cannot query a later capture");
    io::printfn("Read-only display probe: %s monitors, awareness%s; no window or awareness changes",captured.length,awareness_before);
}
fn void run()
{
    abi(); fake_native(); native_readonly();
    io::printn("Display V174 native checks passed: SDK facts, latched bounded staging/failure and current read-only monitor metadata");
}
