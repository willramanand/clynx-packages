module window_controls_checks;
import platform::windowing, std::io, libc;
alias controls=module platform::windowing;
fn void check(bool ok,String message)
{ if (!ok) { io::eprintfn("Window controls failure: %s",message); libc::exit(1); } }
macro bool @fault_is(#expression,fault expected)
{ if (catch error=#expression) return error==expected; return false; }
fn void run()
{
    controls::Options options=controls::options("Window café",640,480)!!;
    check(options.resizable && options.minimizable && options.show && options.focus && options.titlebar && options.movable && !options.close_requests && options.kind==controls::Kind.NORMAL,"Legacy creation defaults remain normal movable shown focused native-titlebar windows");
    options.movable=false;check(!options.canonical()!!.movable,"V258 copied custom-drag policy survives canonical admission");options.movable=true;
    controls::Options copied=options; options.title_storage[0]='?';
    check(copied.title_storage[0]=='W',"Creation title is a copied value");
    check(@fault_is(controls::options("bad\0title"),controls::INVALID_OPTIONS) && @fault_is(controls::options("",0,1),controls::INVALID_OPTIONS),"Malformed title and empty client sizes reject at value boundary");
    options=copied; options.min_width=100;
    check(@fault_is(options.canonical(),controls::INVALID_OPTIONS),"Minimum dimensions must be a complete optional size");
    options=copied; options.kind=bitcast((uint)99,controls::Kind);
    check(@fault_is(options.canonical(),controls::INVALID_OPTIONS),"Unknown kind rejects before native creation");
    options=copied.on_display("\\\\.\\DISPLAY1")!!;
    check(options.display_length==12,"Display selection copies the exact native device name without exposing a monitor handle");
    controls::State state={.bounds={-100,20,640,480},.restore_bounds={-100,20,640,480},.dpi=144,.scale=1.5f};
    check(state.valid() && state.title()!!=="" && state.display_name()!!=="","State preserves device client-screen coordinates and independent DPI metadata");
    state.scale=1;
    check(!state.valid(),"Malformed scale/DPI snapshot is rejected atomically by typed bridge");
    state.scale=1.5f; state.awareness=controls::DpiAwareness.PER_MONITOR_V2;
    check(state.valid(),"Copied window awareness distinguishes PMv2 without changing caller policy");
    state.awareness=bitcast((uint)99,controls::DpiAwareness);
    check(!state.valid(),"Unknown copied awareness enum rejects rather than implying DPI qualification");
    io::printn("Windows controls V199 copied value checks passed: defaults, UTF8/title/display copies, minimum/enum/bounds admission and explicit device/DPI metadata");
}
