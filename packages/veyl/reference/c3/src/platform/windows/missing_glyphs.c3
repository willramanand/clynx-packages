// GPUI PlatformTextSystem::set_missing_glyph_sink, platform.rs:1551,
// defaults to no-op; pinned Windows direct_write.rs:124-204 has no override.
// Zed Industries, Apache-2.0. This hook claims no native Windows detection.
module text::backend;
import text @public;
fn void set_missing_glyph_sink(text::TextSystem* system,text::MissingGlyphSink sink={}) {}
