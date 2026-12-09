// Pinned GPUI PlatformTextSystem::prewarm_fonts default: platform.rs:1557.
// Windows direct_write.rs impl at 124-204 does not override that empty hook.
// Zed Industries, Apache-2.0. This is the source Windows contract: font
// resolution is performed by TextSystem before this hook; no extra native
// shaping/raster/cache warming or performance improvement is claimed.
module text::backend;
import text;
fn void prewarm_fonts(FaceData*[] faces) {}
