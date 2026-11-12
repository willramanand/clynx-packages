module text::backend @private;
import text::geometry, render::color, text;
struct Metrics { float trailing_width, height,baseline; }
struct Overhang { float left, top, right, bottom; }
struct Layout { void* state; Metrics metrics; Overhang overhang; float ascent,descent; }
struct FontData { void* state; }
struct FallbackData { void* state; }
struct FaceData { void* state; }
struct ColorLayerInfo { geometry::Rect bounds; color::Linear color; uint ordinal; bool palette; }
enum ShapeResult : uint { OK, FAILED, FULL }
enum GlyphImageResult : uint { OK, FAILED, UNAVAILABLE }
enum GlyphRasterResult : uint { OK, FAILED, FULL, UNAVAILABLE, UNSUPPORTED }
struct GlyphRasterData { text::GlyphRasterInfo info; text::GlyphRasterLayer[text::GLYPH_RASTER_LAYER_LIMIT] layers; char[] masks; }
fn void GlyphRasterData.close(&self) { mem::free(self.masks); *self={}; }
struct ShapeRun { uint font,first,count; float font_size; bool rtl,color_font; }
enum ColorResult : uint { OK, FAILED, FULL }
// Selected backend implements Layout.open_font(String,float,text::Font), close and
// raster(char[],uint,uint,float,float). Atlas owns only copied C3 values/pixels.
// Layout.open_runs(String,float,text::FontRuns) shapes the entire UTF8 line in
// one native layout; the backend converts validated run lengths to native ranges.
// Geometry queries accept the original UTF8 value + byte positions and return
// text::geometry values. Backend-specific code handles native offset conversion.
