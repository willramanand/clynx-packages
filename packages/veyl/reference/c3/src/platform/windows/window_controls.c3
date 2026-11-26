// Private Win32 conversion. Public APIs carry copied C3 values only.
module platform::window;
import platform, platform::windows::raw @public, platform::windowing @public;
alias raw=module platform::windows::raw;
alias controls=module platform::windowing;
fn Window? open_options(controls::Options options)
{
    options=options.canonical()!;
    if (!raw::verify_input_abi() || !raw::verify_window_control_abi()) return WINDOW_FAILED~;
    raw::WindowOptions native={.title_length=options.title_length,.kind=(uint)options.kind,
        .x=options.bounds.x,.y=options.bounds.y,.width=options.bounds.width,.height=options.bounds.height,
        .min_width=options.min_width,.min_height=options.min_height,.display_length=options.display_length};
    native.title=options.title_storage; native.display=options.display_storage;
    native.flags=(options.positioned ? 1U : 0U)|(options.resizable ? 2U : 0U)|(options.minimizable ? 4U : 0U)|
        (options.show ? 8U : 0U)|(options.focus ? 16U : 0U)|(options.titlebar ? 32U : 0U)|(options.close_requests ? 64U : 0U)|(options.chrome==controls::ChromeMode.CLIENT ? 128U : 0U)|(!options.movable ? 256U : 0U)|((uint)options.background<<9)|((uint)options.initial_state<<12);
    raw::NativeWindow* state=raw::open_options(&native);
    if (!state) return WINDOW_FAILED~;
    return {state,platform::thread_id()};
}
fn void? control_window_ok(Window window) @private
{
    if (!window.state) return controls::WINDOW_CLOSED~;
    if (window.thread!=platform::thread_id()) return WINDOW_FAILED~;
}
fn void? control_result(int status) @private
{ if (!status) return controls::WINDOW_CLOSED~; if (status<0) return WINDOW_FAILED~; }
fn controls::State? query(Window window)
{
    control_window_ok(window)!;
    raw::WindowState native;
    control_result(raw::window_state(window.state,&native))!;
    if (!native.identity || native.flags & ~31U || native.awareness>4) return controls::INVALID_STATE~;
    controls::State result={.bounds={native.x,native.y,native.width,native.height},
        .restore_bounds={native.restore_x,native.restore_y,native.restore_width,native.restore_height},
        .dpi=native.dpi,.scale=(float)native.dpi/96.0f,.awareness=(controls::DpiAwareness)native.awareness,.visible=(native.flags&1)!=0,.active=(native.flags&2)!=0,
        .minimized=(native.flags&4)!=0,.maximized=(native.flags&8)!=0,.fullscreen=(native.flags&16)!=0,
        .display_storage=native.display,.display_length=native.display_length,.title_storage=native.title,.title_length=native.title_length};
    if (native.close_sequence) result.close_request={native.identity,native.close_sequence};
    if (!result.valid()) return controls::INVALID_STATE~;
    return result;
}
fn controls::WindowBounds? window_bounds(Window window)=>query(window)!.window_bounds();
fn void? command(Window window,controls::Command command)
{
    control_window_ok(window)!;
    if ((uint)command>6) return controls::INVALID_OPTIONS~;
    control_result(raw::window_command(window.state,(uint)command))!;
}
fn void? set_title(Window window,String title)
{
    control_window_ok(window)!; (void)controls::options(title,1,1)!;
    control_result(raw::window_title(window.state,title.ptr,(uint)title.len))!;
}
fn void? resize(Window window,uint width,uint height)
{
    control_window_ok(window)!; (void)controls::options("",width,height)!;
    control_result(raw::window_resize(window.state,width,height))!;
}
fn void? decide_close(Window window,controls::CloseRequest request,bool accept)
{
    control_window_ok(window)!;
    if (!request.present()) return controls::STALE_CLOSE_REQUEST~;
    int result=raw::close_decision(window.state,request.window,request.sequence,(int)accept);
    if (!result) return controls::STALE_CLOSE_REQUEST~;
    if (result<0) return WINDOW_FAILED~;
}
fn void? set_cursor(Window window,controls::CursorStyle style)
{
    control_window_ok(window)!;
    if ((uint)style>20) return controls::INVALID_OPTIONS~;
    control_result(raw::window_set_cursor(window.state,(uint)style))!;
}
fn controls::CursorStyle? cursor_style(Window window)
{
    control_window_ok(window)!; uint style;
    control_result(raw::window_cursor(window.state,&style))!;
    if (style>20) return controls::INVALID_STATE~;
    return (controls::CursorStyle)style;
}

module platform::windowing;
import platform::windows::raw @public;
// Read-only caller-thread metadata; application startup chooses DPI policy.
fn DpiAwareness current_awareness()
{
    uint value=raw::thread_awareness();
    return value<=4 ? (DpiAwareness)value : DpiAwareness.UNKNOWN;
}
