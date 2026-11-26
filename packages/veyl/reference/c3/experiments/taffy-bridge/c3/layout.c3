module probe;
import std::math;
import probe::raw @public;

enum Display : uint { FLEX, GRID, HIDDEN, BLOCK }
enum Direction : uint { ROW, COLUMN, ROW_REVERSE, COLUMN_REVERSE }
struct Length { bool definite; float pixels; }
fn Length px(float pixels) => {true,pixels};
struct Node
{
    uint parent;
    Display display;
    Direction direction;
    uint columns;
    Length width;
    Length height;
    float grow;
    float shrink;
    float gap_x;
    float gap_y;
    float padding;
    float intrinsic_width;
    float intrinsic_height;
}
struct Bounds { float x; float y; float width; float height; }
struct Scratch @private { raw::Node[4096] packets; raw::Bounds[4096] results; ushort[4096] depths; }
excuse { INVALID_LAYOUT, NATIVE_LAYOUT_FAILED, ABI_MISMATCH }

fn bool nonnegative(float value) @private => math::is_finite(value) && value >= 0;

fn Scratch*? stage(Node[] nodes, sz capacity) @private
{
    if (!nodes.len || nodes.len > 4096 || capacity < nodes.len) return INVALID_LAYOUT~;
    if (raw::abi(0) != 2 || raw::abi(1) != raw::Node::size || raw::abi(2) != raw::Node::alignment ||
        raw::abi(3) != raw::Bounds::size || raw::abi(4) != raw::Bounds::alignment || raw::abi(5) != 16 || raw::abi(6) != 48 ||
        raw::abi(7) != raw::Measurement::size || raw::abi(8) != raw::Measurement::alignment ||
        raw::abi(9) != raw::MeasuredSize::size || raw::abi(10) != raw::Space::size) return ABI_MISMATCH~;
    Scratch* scratch = mem::new(Scratch);
    defer catch mem::free(scratch);
    foreach (index, node : nodes)
    {
        if ((index == 0 && node.parent != uint::max) || (index > 0 && (sz)node.parent >= index) ||
            (uint)node.display > (uint)Display.BLOCK || (uint)node.direction > (uint)Direction.COLUMN_REVERSE ||
            node.columns > 64 || (node.display == Display.GRID ? node.columns == 0 : node.columns != 0) ||
            (node.width.definite && !nonnegative(node.width.pixels)) || (node.height.definite && !nonnegative(node.height.pixels)) ||
            !nonnegative(node.grow) || !nonnegative(node.shrink) || !nonnegative(node.gap_x) || !nonnegative(node.gap_y) ||
            !nonnegative(node.padding) || !nonnegative(node.intrinsic_width) || !nonnegative(node.intrinsic_height)) return INVALID_LAYOUT~;
        if (index > 0)
        {
            scratch.depths[index] = scratch.depths[node.parent] + 1;
            if (scratch.depths[index] > 256) return INVALID_LAYOUT~;
        }
        scratch.packets[index] = {node.parent,(uint)node.display,(uint)node.direction,node.columns,
            node.width.definite ? node.width.pixels : -1,node.height.definite ? node.height.pixels : -1,
            node.grow,node.shrink,node.gap_x,node.gap_y,node.padding,node.intrinsic_width,node.intrinsic_height};
    }
    return scratch;
}
fn void publish(Scratch* scratch, sz count, Bounds[] output) @private
{
    for (sz index=0; index < count; index++)
    {
        raw::Bounds value = scratch.results[index];
        output[index] = {value.x,value.y,value.width,value.height};
    }
}

// Values/slices only; raw packets and their pointers exist only during this call.
fn void? layout(Node[] nodes, float width, float height, Bounds[] output)
{
    if (!nonnegative(width) || !nonnegative(height)) return INVALID_LAYOUT~;
    Scratch* scratch = stage(nodes,output.len)!;
    defer mem::free(scratch);
    int code = raw::layout(&scratch.packets[0],(uint)nodes.len,width,height,&scratch.results[0],(uint)nodes.len);
    if (code) return NATIVE_LAYOUT_FAILED~;
    publish(scratch,nodes.len,output);
}
