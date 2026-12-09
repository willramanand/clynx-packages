// Checked public renderer routing and real native ABI facts; no window opens.
module native_window_controls_checks;
import gpu @public, platform::windowing, platform::windows::raw @public, window_controls_checks, ownership, platform, std::io;
alias checks=module window_controls_checks;
alias controls=module platform::windowing;
alias raw=module platform::windows::raw;
fn void run()
{
    checks::check(raw::verify_window_control_abi(),"Native compiled window-control structs/offsets/constants agree with private C3 ABI");
    gpu::RendererOwner absent;
    checks::check(checks::@fault_is(gpu::window_state(absent),ownership::STALE_HANDLE) &&
        checks::@fault_is(gpu::window_command(absent,controls::Command.ACTIVATE),ownership::STALE_HANDLE) &&
        checks::@fault_is(gpu::set_window_title(absent,"ignored"),ownership::STALE_HANDLE) &&
        checks::@fault_is(gpu::resize_window(absent,100,100),ownership::STALE_HANDLE) &&
        checks::@fault_is(gpu::decide_window_close(absent,{1,1},true),ownership::STALE_HANDLE),"Every public renderer control validates its typed lease before any native operation");
    gpu::RendererRegistry registry;
    gpu::RendererOwner empty=registry.new({})!!;
    checks::check(checks::@fault_is(gpu::window_state(empty),gpu::INITIALIZATION_FAILED),"An empty admitted renderer cannot dereference absent private state"); empty.release()!!;
    gpu::State* state=mem::new(gpu::State); state.thread=platform::thread_id();
    gpu::RendererOwner owner=registry.new({state})!!; gpu::RendererOwner copied=owner;
    uint thread=state.thread; state.thread++;
    checks::check(checks::@fault_is(gpu::window_command(owner,controls::Command.MINIMIZE),gpu::WRONG_THREAD),"Optimized renderer controls retain owning-thread guard"); state.thread=thread;
    checks::check(checks::@fault_is(gpu::window_state(owner),controls::WINDOW_CLOSED),"Absent closed native window fails before raw Win32 query");
    owner.release()!!;
    checks::check(checks::@fault_is(gpu::window_command(copied,controls::Command.HIDE),ownership::STALE_HANDLE),"Released renderer aliases cannot reach reused or freed native state");
    registry.close()!!;
    io::printn("Windows controls V199 renderer checks passed: compiled ABI, stale/empty/thread/closed guards and explicit owner cleanup; no windows");
}
