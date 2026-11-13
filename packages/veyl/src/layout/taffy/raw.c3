// Private rich layout packets; no Taffy IDs cross this boundary.
module layout::taffy::raw @private;
struct Value { uint kind; float value; }
struct Edges { Value left; Value top; Value right; Value bottom; }
struct Placement { uint kind; int value; }
struct Track { Value min,max; }
struct Tracks { Track[16] entries; uint count; }
struct Style
{
    uint display, direction, wrap, position;
    uint overflow_x, overflow_y;
    uint align_items, align_self, align_content, justify_content;
    uint columns, rows, column_min, row_min;
    Value width, height, min_width, min_height, max_width, max_height, basis;
    Edges margin, inset, padding, border;
    Value gap_x, gap_y;
    float scrollbar_width, grow, shrink, aspect_ratio;
    uint has_aspect_ratio;
    Placement column_start, column_end, row_start, row_end;
    Tracks grid_columns,grid_rows,auto_columns,auto_rows;
    uint grid_enabled,grid_flow,justify_items,justify_self;
}
struct Node { uint parent; Style style; }
struct Bounds { float x; float y; float width; float height; }
struct BoxEdges { float left,top,right,bottom; }
struct BoxBounds { Bounds bounds; BoxEdges content,border; }
struct Space { uint width_kind; uint height_kind; float width; float height; }
struct Measurement
{
    uint node, known_mask, width_kind, height_kind;
    float known_width, known_height, available_width, available_height;
}
struct MeasuredSize { float width; float height; }
alias MeasureFn=fn int(Measurement* input, MeasuredSize* output, void* context);
extern fn uint abi(uint field) @cname("gpui_c3_layout_abi");
extern fn int compute(uint version,Node* nodes, uint count, Space* space, MeasureFn measure, void* context, Bounds* output, uint capacity) @cname("gpui_c3_layout_compute_v2");

extern fn int compute_boxes(uint version,Node* nodes,uint count,Space* space,MeasureFn measure,void* context,BoxBounds* output,uint capacity) @cname("gpui_c3_layout_compute_v3");
// Private retained adapter extends the kernel without changing v2/v3 packets.
struct MeasureMeta { uint dynamic; float width,height; }
extern fn uint cache_abi(uint field) @cname("gpui_c3_layout_cache_abi");
extern fn void* cache_create(uint version) @cname("gpui_c3_layout_cache_create");
extern fn void cache_destroy(void* cache) @cname("gpui_c3_layout_cache_destroy");
extern fn void cache_reset(void* cache) @cname("gpui_c3_layout_cache_reset");
extern fn int cache_stats(uint version,void* cache,ulong* output,uint capacity) @cname("gpui_c3_layout_cache_stats");
extern fn int compute_cached(uint version,void* cache,Node* nodes,MeasureMeta* metadata,uint count,Space* space,float scale,uint snap,MeasureFn measure,void* context,BoxBounds* output,uint capacity) @cname("gpui_c3_layout_compute_cached_v4");
