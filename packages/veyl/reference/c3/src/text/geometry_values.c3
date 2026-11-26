module text::geometry;
struct Caret { float x, y, height; }
struct Hit { uint offset; bool inside, trailing; }
struct Rect { float x, y, width, height; }
struct Regions { Rect[64] storage; uint count; }
