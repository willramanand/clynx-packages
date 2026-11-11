// Selected FontId/TextSystem metric contracts adapt pinned GPUI text_system.rs.
// Zed Industries, Apache-2.0. Checked service epochs and C3 ownership original.
module text;
const FONT_SERVICE_LIMIT=64;
const FONT_QUERY_CACHE=64;
struct FontId { ulong system,epoch; uint index; }
struct GlyphId { FontId font; uint index; }
excuse { TEXT_SYSTEM_CLOSED, TEXT_SYSTEM_MOVED, TEXT_SYSTEM_INITIALIZED, STALE_FONT_ID, INVALID_GLYPH_ID, MISSING_GLYPH, FONT_IDENTITY_EXHAUSTED }
fn bool FontId.equals(self,FontId other) => self.system==other.system && self.epoch==other.epoch && self.index==other.index;
fn bool GlyphId.equals(self,GlyphId other) => self.font.equals(other.font) && self.index==other.index;

module text::geometry;
struct Size { float width,height; }
