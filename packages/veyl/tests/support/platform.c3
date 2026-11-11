// Deterministic test-only backend. No project window, GPU or text backend. Standard-library threads use OS synchronization.
module platform;
fn OperatingSystem current() => OperatingSystem.WINDOWS;
fn Capabilities capabilities() => {};
import std::atomic;
tlocal uint local_thread;
uint next_thread = 1;
fn uint thread_id()
{
    if (!local_thread) local_thread = atomic::fetch_add(&next_thread, (uint)1);
    return local_thread;
}
fn ulong ticks() => 0;

module text::backend;
import text::geometry, text;
fn bool Layout.open(&self, String value, uint size) => false;
fn bool Layout.open_font(&self, String value, uint size, text::Font font) => false;
fn void Layout.close(&self) { self.state = null; }
fn bool Layout.raster(&self, char[] pixels, uint width, uint height, float x, float y) => false;
fn bool Layout.caret(&self, String value, uint offset, geometry::Caret* output) => false;
fn bool Layout.hit(&self, String value, float x, float y, geometry::Hit* output) => false;
fn bool Layout.regions(&self, String value, uint start, uint end, geometry::Regions* output) => false;

module image::backend;
import image;
fn Decoded? decode(char[] bytes, Format format) => image::UNSUPPORTED_FORMAT~;

module input::keyboard::backend;
import input::keyboard;
fn void? capture(keyboard::Snapshot* output) => keyboard::UNAVAILABLE~;
