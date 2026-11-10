module platform;
import platform::windows::raw @public;
fn OperatingSystem current() => OperatingSystem.WINDOWS;
fn Capabilities capabilities() => {true, true, true, true, true, false, true, raw::key_text_supported() != 0};
fn uint thread_id() => raw::thread_id();
fn ulong ticks() => raw::ticks();
