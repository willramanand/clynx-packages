module text::backend @private;
struct Metrics { float trailing_width, height; }
struct Overhang { float left, top, right, bottom; }
struct Layout { void* state; Metrics metrics; Overhang overhang; }
// Selected backend implements Layout.open(String,uint), close and
// raster(char[],uint,uint,float,float). Atlas owns only copied C3 values/pixels.
