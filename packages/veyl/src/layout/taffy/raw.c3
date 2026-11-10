// Private, short-lived ABI packets. No Taffy node IDs escape the native call.
module layout::taffy::raw @private;
struct Node
{
    uint parent;
    uint display;
    uint direction;
    uint columns;
    float width;
    float height;
    float grow;
    float shrink;
    float gap_x;
    float gap_y;
    float padding;
    float intrinsic_width;
    float intrinsic_height;
}
struct Bounds { float x; float y; float width; float height; }
struct Space { uint width_kind; uint height_kind; float width; float height; }
struct Measurement
{
    uint node;
    uint known_mask;
    uint width_kind;
    uint height_kind;
    float known_width;
    float known_height;
    float available_width;
    float available_height;
}
struct MeasuredSize { float width; float height; }
alias MeasureFn = fn int(Measurement* input, MeasuredSize* output, void* context);
extern fn uint abi(uint field) @cname("gpui_taffy_probe_abi");
extern fn int layout(Node* nodes, uint count, float width, float height, Bounds* output, uint capacity) @cname("gpui_taffy_probe_layout");
extern fn int measured(Node* nodes, uint count, Space* space, MeasureFn measure, void* context, Bounds* output, uint capacity) @cname("gpui_taffy_probe_measured");
