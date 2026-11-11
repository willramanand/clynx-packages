module text::backend @private;
struct Metrics { float trailing_width, height; }
struct Overhang { float left, top, right, bottom; }
struct Layout { void* state; Metrics metrics; Overhang overhang; }
struct FontData { void* state; }
// Selected backend implements Layout.open_font(String,uint,text::Font), close and
// raster(char[],uint,uint,float,float). Atlas owns only copied C3 values/pixels.
// Geometry queries accept the original UTF8 value + byte positions and return
// text::geometry values. Backend-specific code handles native offset conversion.
