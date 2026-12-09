module native_pointer_checks;
import gpu @public, platform::windowing, platform::windows::raw @public, input, pointer_checks, ownership, platform, text, std::io;
alias controls=module platform::windowing;
alias raw=module platform::windows::raw;
alias checks=module pointer_checks;
fn void run()
{
    checks::editor_checks(text::font()!!);
    checks::check(raw::verify_input_abi(),"Compiled native pointer packet size/offsets/constants match C3 ABI");
    raw::Event packet={.kind=(uint)input::Kind.PRESS,.button=5,.click_count=3,.x=-8,.y=40};
    input::Event decoded=raw::decode(packet)!!;
    checks::check(decoded.button==input::MouseButton.FORWARD && decoded.click_count==3 && decoded.x==-8,"Native signed pointer coordinates and source click count survive copied decode");
    packet.button=99;
    checks::check(checks::@fault_is(raw::decode(packet),input::INVALID_EVENT),"Native unknown pointer metadata rejects before enum conversion");
    raw::Input* native=mem::new(raw::Input); defer mem::free(native);
    input::Batch* output=mem::new(input::Batch); defer mem::free(output); output.count=17;
    native.count=1; native.events[0]=packet;
    checks::check(checks::@fault_is(raw::normalize(native,output),input::INVALID_EVENT) && output.count==17,"Malformed late pointer event preserves caller's copied output");
    gpu::RendererOwner absent;
    checks::check(checks::@fault_is(gpu::set_cursor(absent,controls::CursorStyle.IBEAM),ownership::STALE_HANDLE) &&
        checks::@fault_is(gpu::cursor_style(absent),ownership::STALE_HANDLE),"Cursor transport rejects absent checked renderer authority before Win32");
    gpu::RendererRegistry registry; gpu::State* state=mem::new(gpu::State); state.thread=platform::thread_id();
    gpu::RendererOwner owner=registry.new({state})!!; uint thread=state.thread; state.thread++;
    checks::check(checks::@fault_is(gpu::set_cursor(owner,controls::CursorStyle.POINTING_HAND),gpu::WRONG_THREAD),"Optimized cursor setter retains owning-thread guard"); state.thread=thread;
    checks::check(checks::@fault_is(gpu::cursor_style(owner),controls::WINDOW_CLOSED),"Cursor query rejects absent closed native window");
    owner.release()!!; registry.close()!!;
    io::printn("Pointer V203 native bridge checks passed: ABI, copied rich packet admission/atomicity and checked renderer cursor authority; no windows");
}
