// Private, short-lived ABI packets. No Taffy node IDs escape the native call.
module probe::raw @private;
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
extern fn uint abi(uint field) @cname("gpui_taffy_probe_abi");
extern fn int layout(Node* nodes, uint count, float width, float height, Bounds* output, uint capacity) @cname("gpui_taffy_probe_layout");
