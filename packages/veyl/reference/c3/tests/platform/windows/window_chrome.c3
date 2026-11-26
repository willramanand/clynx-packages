// Native packet decoding/renderer authority only. No window is created.
module platform::window;
import platform::windows::raw @public,platform::windowing,window_chrome_checks;
alias chrome_checks=module window_chrome_checks;
alias wc=module platform::windowing;
alias nr=module platform::windows::raw;
fn void chrome_packet_checks()
{
    nr::ChromeStatusPacket packet={.abi=1,.mode=1,.width=640,.height=480,.dpi=96};
    chrome_checks::check(decode_chrome(packet)!!.width==640,"private native chrome codec returns copied metrics");
    packet.ready=2;chrome_checks::check(chrome_checks::@fault_is(decode_chrome(packet),wc::INVALID_STATE),"native malformed bool rejects before public return");
    nr::FrameStatusPacket frame={.abi=1,.configured=1,.requested={.abi=1,.dark=1},.accepted=5};
    wc::FrameAppearanceStatus decoded=decode_frame(frame)!!;
    chrome_checks::check(decoded.accepted.dark&&decoded.accepted.border&&!decoded.accepted.corners,"independent attribute acceptance bits decoded exactly");
    frame.accepted=32;chrome_checks::check(chrome_checks::@fault_is(decode_frame(frame),wc::INVALID_STATE),"unknown native acceptance flags reject");
    frame.accepted=0;frame.requested.dark=2;chrome_checks::check(chrome_checks::@fault_is(decode_frame(frame),wc::INVALID_STATE),"native appearance bool validated before cast");
}

module native_window_chrome_checks;
import gpu @public,platform,platform::window @public,platform::windowing,platform::windows::raw @public,window_chrome_checks,ownership,std::io;
alias checks=module window_chrome_checks;
alias ch=module platform::windowing;
alias raw=module platform::windows::raw;
fn void run()
{
    checks::check(raw::verify_chrome_abi()&&raw::verify_window_control_abi(),"actual nativeC sizes/offsets/versions and newcreationflag agree");platform::window::chrome_packet_checks();
    gpu::RendererOwner absent;
    checks::check(checks::@fault_is(gpu::set_window_chrome(absent,checks::layout()),ownership::STALE_HANDLE)&&
        checks::@fault_is(gpu::window_chrome(absent),ownership::STALE_HANDLE)&&
        checks::@fault_is(gpu::set_frame_appearance(absent,{}),ownership::STALE_HANDLE)&&
        checks::@fault_is(gpu::frame_appearance(absent),ownership::STALE_HANDLE),"all renderer routes validate lease before native access");
    gpu::RendererRegistry registry;gpu::RendererOwner empty=registry.new({})!!;
    checks::check(checks::@fault_is(gpu::window_chrome(empty),gpu::INITIALIZATION_FAILED),"empty renderer has no native chrome target");empty.release()!!;
    gpu::State* state=mem::new(gpu::State);state.thread=platform::thread_id();gpu::RendererOwner owner=registry.new({state})!!;gpu::RendererOwner stale=owner;
    state.thread++;checks::check(checks::@fault_is(gpu::set_window_chrome(owner,checks::layout()),gpu::WRONG_THREAD),"optimized owning-thread guard retained");state.thread--;
    checks::check(checks::@fault_is(gpu::window_chrome(owner),ch::WINDOW_CLOSED)&&checks::@fault_is(gpu::set_frame_appearance(owner,{}),ch::WINDOW_CLOSED),"closed/absent window fails before Win32");
    owner.release()!!;checks::check(checks::@fault_is(gpu::frame_appearance(stale),ownership::STALE_HANDLE),"released renderer alias cannot query freed native state");registry.close()!!;
    io::printn("Native window chrome checks passed: actualABI facts, malformed packet decoding, typed lease/thread/empty/closed guards and cleanup; no windows");
}
