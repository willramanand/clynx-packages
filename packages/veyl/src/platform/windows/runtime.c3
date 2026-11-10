module platform;
import platform::windows::raw @public;
fn OperatingSystem current() => OperatingSystem.WINDOWS;
fn Capabilities capabilities() => {true, true, true, false, false, false};
fn uint thread_id() => raw::thread_id();
fn ulong ticks() => raw::ticks();
