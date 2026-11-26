// Read-only Windows display queries. Selected enumeration/monitor metadata
// contracts: Zed GPUI gpui_windows/src/display.rs at f0d896f2c18a543335eb155f729d36b624695591,
// blob ea95303bb29685e08d633efcba2650ca9c98835c, Apache-2.0.
// Original C3 staging, awareness tagging and resource-scale API selection.
module platform::windows::displays @private;
import platform::displays @public;
import platform::windows::display_refresh @public;
alias displays=module platform::displays;
struct NativeRect { int left,top,right,bottom; }
struct NativeMonitor { uint size; NativeRect bounds,work; uint flags; ushort[32] name; }
alias EnumCallback=fn int(void*,void*,NativeRect*,iptr);
alias Enumerate=fn int(void*,NativeRect*,EnumCallback,iptr);
alias ReadMonitor=fn int(void*,NativeMonitor*);
alias ReadScale=fn int(void*,uint*);
alias ReadContext=fn void*();
alias ReadAwareness=fn int(void*);
alias ToUtf8=fn int(uint,uint,ushort*,int,char*,int,char*,int*);
extern fn int enum_monitors(void* dc,NativeRect* clip,EnumCallback callback,iptr context) @cname("EnumDisplayMonitors");
extern fn int get_monitor(void* monitor,NativeMonitor* output) @cname("GetMonitorInfoW");
extern fn int get_scale(void* monitor,uint* output) @cname("GetScaleFactorForMonitor");
extern fn void* get_context() @cname("GetThreadDpiAwarenessContext");
extern fn int get_awareness(void* context) @cname("GetAwarenessFromDpiAwarenessContext");
extern fn int to_utf8(uint codepage,uint flags,ushort* source,int length,char* output,int capacity,char* fallback,int* replaced) @cname("WideCharToMultiByte");
struct Api { Enumerate enumerate; ReadMonitor info; ReadScale scale; ReadContext context; ReadAwareness awareness; ToUtf8 utf8; }
Api api={&enum_monitors,&get_monitor,&get_scale,&get_context,&get_awareness,&to_utf8};
const uint PRIMARY=1;
const UTF8=65001;
const STRICT_UTF16=128;
struct Capture { displays::Snapshot* snapshot; Api* api; fault error; display_refresh::ReadMode refresh; }
fn bool to_rect(NativeRect native,displays::Rect* output) @private
{
    long width=(long)native.right-(long)native.left;
    long height=(long)native.bottom-(long)native.top;
    if (width<=0 || height<=0 || width>uint::max || height>uint::max) return false;
    *output={native.left,native.top,(uint)width,(uint)height}; return true;
}
fn void? append(Capture* context,void* monitor) @private
{
    if (!monitor) return displays::PLATFORM_FAILED~;
    if (context.snapshot.length==displays::LIMIT) return displays::CAPACITY~;
    NativeMonitor native={.size=NativeMonitor::size};
    if (!context.api.info(monitor,&native) || native.size!=NativeMonitor::size || (native.flags & ~PRIMARY)) return displays::PLATFORM_FAILED~;
    displays::Info copied;
    if (!to_rect(native.bounds,&copied.bounds) || !to_rect(native.work,&copied.work_area)) return displays::PLATFORM_FAILED~;
    copied.primary=(native.flags&PRIMARY)!=0;
    uint length=0; while (length<32 && native.name[length]) length++;
    if (!length || length==32) return displays::PLATFORM_FAILED~;
    int needed=context.api.utf8(UTF8,STRICT_UTF16,&native.name[0],(int)length,null,0,null,null);
    if (needed<=0 || needed>displays::NAME_LIMIT) return displays::PLATFORM_FAILED~;
    int written=context.api.utf8(UTF8,STRICT_UTF16,&native.name[0],(int)length,&copied.name_storage[0],needed,null,null);
    if (written!=needed) return displays::PLATFORM_FAILED~;
    copied.name_length=(uint)written;
    display_refresh::Interval interval=display_refresh::query(&native.name[0],context.refresh);
    copied.refresh_interval_known=interval.known;copied.refresh_interval_ns=interval.nanoseconds;
    // On HRESULT failure the API may supply a fallback percentage. It is never
    // published as successful evidence for this monitor.
    if (context.api.scale(monitor,&copied.preferred_scale_percent)<0) return displays::PLATFORM_FAILED~;
    if (!copied.valid()) return displays::PLATFORM_FAILED~;
    context.snapshot.entries[context.snapshot.length++]=copied;
}
fn int monitor_callback(void* monitor,void* dc,NativeRect* rectangle,iptr payload)
{
    Capture* context=(Capture*)payload;
    if (!context || context.error) return 0;
    if (catch err=append(context,monitor)) { context.error=err; return 0; }
    return 1;
}
fn void? query(displays::Snapshot* output,Api* source,display_refresh::ReadMode refresh=null)
{
    if (!output) return displays::INVALID_SNAPSHOT~;
    if (!source || !source.enumerate || !source.info || !source.scale || !source.context || !source.awareness || !source.utf8) return displays::UNAVAILABLE~;
    void* awareness_context=source.context();
    if (!awareness_context) return displays::PLATFORM_FAILED~;
    int awareness=source.awareness(awareness_context);
    if (awareness<0 || awareness>2) return displays::PLATFORM_FAILED~;
    // query's caller owns unpublished scratch, but isolate its output too so
    // direct native failure probes obey the same atomic publication rule.
    displays::Snapshot* staged=mem::new(displays::Snapshot); defer mem::free(staged);
    staged.awareness=(displays::DpiAwareness)awareness;
    Capture context={.snapshot=staged,.api=source,.refresh=refresh};
    int status=source.enumerate(null,null,&monitor_callback,(iptr)&context);
    if (context.error) return context.error~;
    if (!status) return displays::PLATFORM_FAILED~;
    if (!displays::valid_capture(staged)) return displays::INVALID_SNAPSHOT~;
    *output=*staged;
}

module platform::displays::adapter;
import platform::displays, platform::windows::displays @public,platform::windows::display_refresh @public;
alias win=module platform::windows::displays;
fn void? capture(platform::displays::Snapshot* output) => win::query(output,&win::api,&platform::windows::display_refresh::read_mode);
