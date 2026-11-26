// Realtime thread elevation for pinned gpui_windows dispatcher.rs:151-163
// (spawn_realtime). Zed Industries, Apache-2.0. Win32 ABI stays private here.
module platform;
import std::os::win32;
extern fn CInt win32_get_thread_priority(win32::Win32_HANDLE thread) @cname("GetThreadPriority") @private;
const CInt THREAD_PRIORITY_TIME_CRITICAL @private = 15;
fn bool realtime_threads_supported() => true;
// Raise the calling thread to THREAD_PRIORITY_TIME_CRITICAL; false on failure.
fn bool elevate_current_thread_realtime()
    => win32::setThreadPriority(win32::getCurrentThread(), THREAD_PRIORITY_TIME_CRITICAL) != 0;
fn bool current_thread_realtime()
    => win32_get_thread_priority(win32::getCurrentThread()) == THREAD_PRIORITY_TIME_CRITICAL;
