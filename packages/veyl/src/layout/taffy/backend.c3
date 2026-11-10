// Target-selected private ABI adapter. No native packets/IDs in public APIs.
module ui::layout::backend @private;
import ui::layout @public;
import layout::taffy::raw @public;
alias ly=module ui::layout;
struct Scratch @private { raw::Node[ly::NODE_LIMIT] nodes; raw::Bounds[ly::NODE_LIMIT] bounds; }
struct Invocation @private { ly::ComputeNode[] nodes; void* context; ly::MeasureCall measure; fault error; }
fn void? deliver(Invocation* invocation, raw::Measurement* packet, raw::MeasuredSize* output) @private
{
    if ((sz)packet.node >= invocation.nodes.len || packet.known_mask > 3 || packet.width_kind > 2 || packet.height_kind > 2) return ly::INVALID_CONSTRAINT~;
    ly::Measurement input={.node=packet.node,
        .known={{(packet.known_mask & 1) != 0,packet.known_width},{(packet.known_mask & 2) != 0,packet.known_height}},
        .available={{(ly::SpaceKind)packet.width_kind,packet.available_width},{(ly::SpaceKind)packet.height_kind,packet.available_height}}};
    input.validate()!;
    ly::ComputeNode node=invocation.nodes[packet.node];
    ly::Size result=node.style.intrinsic;
    if (input.known.width.known) result.width=input.known.width.pixels;
    if (input.known.height.known) result.height=input.known.height.pixels;
    if (node.measured)
    {
        if (!invocation.measure) return ly::MEASUREMENT_REQUIRED~;
        result=invocation.measure(invocation.context,node.id,input)!;
    }
    result.validate()!;
    *output={result.width,result.height};
}
fn int invoke(raw::Measurement* input, raw::MeasuredSize* output, void* context) @private
{
    Invocation* invocation=context;
    if (invocation.error) return 1;
    if (catch err=deliver(invocation,input,output)) { invocation.error=err; return 1; }
    return 0;
}
fn void? calculate(ly::ComputeNode[] nodes, ly::SpaceSize available, void* context, ly::MeasureCall measure, ly::Bounds[] output)
{
    if (!nodes.len || nodes.len > ly::NODE_LIMIT || output.len < nodes.len) return ly::INVALID_LAYOUT~;
    if (raw::abi(0) != 2 || raw::abi(1) != raw::Node::size || raw::abi(2) != raw::Node::alignment ||
        raw::abi(3) != raw::Bounds::size || raw::abi(4) != raw::Bounds::alignment || raw::abi(5) != 16 || raw::abi(6) != 48 ||
        raw::abi(7) != raw::Measurement::size || raw::abi(8) != raw::Measurement::alignment ||
        raw::abi(9) != raw::MeasuredSize::size || raw::abi(10) != raw::Space::size) return ly::ABI_MISMATCH~;
    Scratch* scratch=mem::new(Scratch); defer mem::free(scratch);
    foreach (index, node : nodes)
    {
        ly::Style style=node.style;
        scratch.nodes[index]={node.parent,(uint)style.display,(uint)style.direction,style.columns,
            style.width.kind == ly::DimensionKind.PIXELS ? style.width.value : -1,
            style.height.kind == ly::DimensionKind.PIXELS ? style.height.value : -1,
            style.grow,style.shrink,style.gap.width,style.gap.height,style.padding,style.intrinsic.width,style.intrinsic.height};
    }
    raw::Space space={(uint)available.width.kind,(uint)available.height.kind,available.width.pixels,available.height.pixels};
    Invocation invocation={nodes,context,measure,{}};
    int code=raw::measured(&scratch.nodes[0],(uint)nodes.len,&space,&invoke,&invocation,&scratch.bounds[0],(uint)nodes.len);
    if (invocation.error) return invocation.error~;
    if (code) return ly::BACKEND_FAILED~;
    foreach (index, node : nodes)
    {
        raw::Bounds bounds=scratch.bounds[index];
        output[index]={bounds.x,bounds.y,bounds.width,bounds.height};
    }
}
