// Original copied color-text values over selected pinned GPUI COLR behavior.
module text;
const COLOR_LAYER_LIMIT=64;
struct ColorText
{
    GlyphLayer[COLOR_LAYER_LIMIT] layers; PaintRect[RICH_RECT_LIMIT] rectangles;
    uint count,rectangle_count; float width,height;
}
// Checked atlas cache identity; assignment does not create an owner or retain.
struct ColorRun { ulong atlas,epoch; uint index; float width,height; }
excuse { STALE_COLOR_RUN, COLOR_ATLAS_MOVED, COLOR_IDENTITY_EXHAUSTED }
