// Deterministic test-only backend. No native window, GPU, text shaper or OS ABI.
module platform;
fn OperatingSystem current() => OperatingSystem.WINDOWS;
fn Capabilities capabilities() => {};
fn uint thread_id() => 1;
fn ulong ticks() => 0;

module text::backend;
import text::geometry;
fn bool Layout.open(&self, String value, uint size) => false;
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
