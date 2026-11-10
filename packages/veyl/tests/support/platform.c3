// Deterministic test-only backend. No native window, GPU, text shaper or OS ABI.
module platform;
fn OperatingSystem current() => OperatingSystem.WINDOWS;
fn Capabilities capabilities() => {};
fn uint thread_id() => 1;
fn ulong ticks() => 0;

module text::backend;
fn bool Layout.open(&self, String value, uint size) => false;
fn void Layout.close(&self) { self.state = null; }
fn bool Layout.raster(&self, char[] pixels, uint width, uint height, float x, float y) => false;
