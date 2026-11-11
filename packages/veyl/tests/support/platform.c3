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
import text::geometry, text, font_fixture;
fn bool Layout.open(&self, String value, uint size) => false;
fn bool Layout.open_font(&self, String value, uint size, text::Font font) => false;
fn bool Layout.open_runs(&self,String value,uint size,text::FontRuns runs) => false;
fn void Layout.close(&self) { self.state = null; }
fn bool Layout.raster(&self, char[] pixels, uint width, uint height, float x, float y) => false;
fn bool Layout.caret(&self, String value, uint offset, geometry::Caret* output) => false;
fn bool Layout.hit(&self, String value, float x, float y, geometry::Hit* output) => false;
fn bool Layout.regions(&self, String value, uint start, uint end, geometry::Regions* output) => false;
fn bool Layout.font_metrics(&self,text::FontMetrics* output) => false;
fn bool Layout.character_metrics(&self,uint scalar,uint pixels,text::GlyphMeasurements* output) => false;
// Explicit test-only provider; no native font parsing or shaping is implied.
fn bool FontData.open(&self,char[] bytes)
{
    if (self.state || ((String)bytes != (String)font_fixture::NARROW[..] && (String)bytes != (String)font_fixture::WIDE[..])) return false;
    self.state=mem::new(char); return true;
}
fn void FontData.close(&self) { mem::free(self.state); self.state=null; }
fn uint FontData.family_count(&self) => self.state ? 1 : 0;
fn bool FontData.contains(&self,String name) => self.state && name == "GPUI-C3-TestFont";
fn uint FontData.family(&self,uint index,char[] output)
{
    String name="GPUI-C3-TestFont";
    if (!self.state || index || output.len<name.len) return 0;
    foreach (i,byte : name) output[i]=byte;
    return (uint)name.len;
}

module image::backend;
import image;
fn Decoded? decode(char[] bytes, Format format) => image::UNSUPPORTED_FORMAT~;

module input::keyboard::backend;
import input::keyboard;
fn void? capture(keyboard::Snapshot* output) => keyboard::UNAVAILABLE~;
