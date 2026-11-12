module platform;
import platform::windows::raw @public;
fn OperatingSystem current() => OperatingSystem.WINDOWS;
// Implemented backend services, not per-window availability or qualification.
fn Capabilities capabilities() => {true, true, true, true, true, true, true, raw::key_text_supported() != 0};
fn uint thread_id() => raw::thread_id();
fn ulong ticks() => raw::ticks();
