// Target-selected private ABI adapter. No native packets/IDs in public APIs.
module ui::layout::backend @private;
import ui::layout @public;
import layout::taffy::raw @public;
alias ly=module ui::layout;
struct Cache { void* native; Scratch scratch; }
fn void Cache.close(&self) { if(self.native)raw::cache_destroy(self.native);self.scratch.close();*self={}; }
fn void Cache.invalidate(&self) { if(self.native)raw::cache_reset(self.native); }
fn void? Cache.counters(&self,ulong[] output)
{
    if(output.len<7)return ly::INVALID_LAYOUT~;
    if(!self.native){foreach(&value:output)*value=0;return;}
    if(raw::cache_stats(1,self.native,output.ptr,(uint)output.len))return ly::BACKEND_FAILED~;
}
struct Scratch @private { raw::Node[] nodes; raw::MeasureMeta[] metadata; raw::BoxBounds[] bounds; }
fn void Scratch.close(&self)
{mem::free(self.nodes.ptr);mem::free(self.metadata.ptr);mem::free(self.bounds.ptr);*self={};}
fn void? Scratch.reserve(&self,uint required)
{
    $assert ly::NODE_LIMIT<=sz::max/raw::Node::size && ly::NODE_LIMIT<=sz::max/raw::MeasureMeta::size && ly::NODE_LIMIT<=sz::max/raw::BoxBounds::size;
    if(!required || required>ly::NODE_LIMIT)return ly::INVALID_LAYOUT~;
    if(self.nodes.len>=required)return;
    uint capacity=8;while(capacity<required){if(capacity>ly::NODE_LIMIT/2){capacity=ly::NODE_LIMIT;break;}capacity*=2;}
    // The public node ceiling bounds all count and byte products.
    self.close();
    self.nodes=mem::alloc_array(raw::Node,capacity);
    self.metadata=mem::alloc_array(raw::MeasureMeta,capacity);
    self.bounds=mem::alloc_array(raw::BoxBounds,capacity);
}
struct Invocation @private { ly::ComputeNode[] nodes; void* context; ly::MeasureCall measure; ly::LayoutOptions options; fault error; }
fn void? deliver(Invocation* invocation, raw::Measurement* packet, raw::MeasuredSize* output) @private
{
    if ((sz)packet.node >= invocation.nodes.len || packet.known_mask > 3 || packet.width_kind > 2 || packet.height_kind > 2) return ly::INVALID_CONSTRAINT~;
    ly::Measurement input={.node=packet.node,
        .known={{(packet.known_mask & 1) != 0,packet.known_width},{(packet.known_mask & 2) != 0,packet.known_height}},
        .available={{(ly::SpaceKind)packet.width_kind,packet.available_width},{(ly::SpaceKind)packet.height_kind,packet.available_height}}};
    input=ly::logical_measurement(input,invocation.options)!;
    ly::ComputeNode node=invocation.nodes[packet.node];
    ly::Size result=node.style.intrinsic;
    if (input.known.width.known) result.width=input.known.width.pixels;
    if (input.known.height.known) result.height=input.known.height.pixels;
    if (node.measured)
    {
        if (!invocation.measure) return ly::MEASUREMENT_REQUIRED~;
        result=invocation.measure(invocation.context,node.id,input)!;
    }
    result=ly::device_measurement(result,invocation.options)!;
    *output={result.width,result.height};
}
// Cache ABI fields 0..5 as the loaded DLL reports them: version, MeasureMeta
// size/alignment/width offset, node limit, depth limit.
fn uint[6] native_cache_abi() @private
{
    uint[6] fields;
    foreach (index, &field : fields) *field=raw::cache_abi((uint)index);
    return fields;
}
// Refuses a DLL whose cache layout or limits differ from this build: the C3
// side sizes copies and depth checks from ly::NODE_LIMIT / ly::DEPTH_LIMIT.
fn bool cache_abi_matches(uint[6] fields, uint width_offset) @private =>
    fields[0]==5 && fields[1]==raw::MeasureMeta::size && fields[2]==raw::MeasureMeta::alignment &&
    fields[3]==width_offset && fields[4]==ly::NODE_LIMIT && fields[5]==ly::DEPTH_LIMIT;
fn int invoke(raw::Measurement* input, raw::MeasuredSize* output, void* context) @private
{
    Invocation* invocation=context;
    if (invocation.error) return 1;
    if (catch err=deliver(invocation,input,output)) { invocation.error=err; return 1; }
    return 0;
}
fn raw::Value dimension(ly::Dimension value) @private => {(uint)value.kind,value.value};
fn raw::Value metric(ly::Metric value) @private => {value.kind == ly::MetricKind.PIXELS ? 1U : 2U,value.value};
fn raw::Value margin(ly::Margin value) @private => {value.kind == ly::MarginKind.AUTO ? 0U : (value.kind == ly::MarginKind.PIXELS ? 1U : 2U),value.value};
fn raw::Edges metrics(ly::MetricEdges value) @private => {metric(value.left),metric(value.top),metric(value.right),metric(value.bottom)};
fn raw::Placement placement(ly::GridPlacement value) @private => {(uint)value.kind,value.value};
fn raw::Value breadth(ly::GridBreadth value) @private => {(uint)value.kind,value.value};
fn raw::Tracks tracks(ly::GridTracks source) @private
{raw::Tracks result;result.count=source.count;for(uint i=0;i<source.count;i++)result.entries[i]={breadth(source.entries[i].min),breadth(source.entries[i].max)};return result;}
fn raw::Style pack(ly::Style s) @private
{
    return {.display=(uint)s.display,.direction=(uint)s.direction,.wrap=(uint)s.wrap,.position=(uint)s.position,
        .overflow_x=(uint)s.overflow_x,.overflow_y=(uint)s.overflow_y,
        .align_items=(uint)s.align_items,.align_self=(uint)s.align_self,.align_content=(uint)s.align_content,.justify_content=(uint)s.justify_content,
        .columns=s.columns,.rows=s.rows,.column_min=(uint)s.column_min,.row_min=(uint)s.row_min,
        .width=dimension(s.width),.height=dimension(s.height),.min_width=dimension(s.min_size.width),.min_height=dimension(s.min_size.height),
        .max_width=dimension(s.max_size.width),.max_height=dimension(s.max_size.height),.basis=dimension(s.basis),
        .margin={margin(s.margin.left),margin(s.margin.top),margin(s.margin.right),margin(s.margin.bottom)},
        .inset={dimension(s.inset.left),dimension(s.inset.top),dimension(s.inset.right),dimension(s.inset.bottom)},
        .padding=metrics(s.padding_edges),.border=metrics(s.border),.gap_x=metric(s.gap_lengths.width),.gap_y=metric(s.gap_lengths.height),
        .scrollbar_width=s.scrollbar_width.value,.grow=s.grow,.shrink=s.shrink,
        .aspect_ratio=s.aspect_ratio,.has_aspect_ratio=(uint)s.has_aspect_ratio,
        .grid_columns=tracks(s.grid.columns),.grid_rows=tracks(s.grid.rows),.auto_columns=tracks(s.grid.auto_columns),.auto_rows=tracks(s.grid.auto_rows),
        .grid_enabled=(uint)s.grid.enabled,.grid_flow=(uint)s.grid.flow,.justify_items=(uint)s.justify_items,.justify_self=(uint)s.justify_self,
        .column_start=placement(s.grid_column.start),.column_end=placement(s.grid_column.end),.row_start=placement(s.grid_row.start),.row_end=placement(s.grid_row.end)};
}
fn void? calculate(Cache* cache,ly::ComputeNode[] nodes, ly::SpaceSize available, void* context, ly::MeasureCall measure, ly::LayoutOptions options, ly::Bounds[] output,ly::BoxInsets[] insets)
{
    if (!nodes.len || nodes.len > ly::NODE_LIMIT || output.len < nodes.len || insets.len < nodes.len) return ly::INVALID_LAYOUT~;
    Scratch* scratch=&cache.scratch;scratch.reserve((uint)nodes.len)!;
    uptr base=(uptr)&scratch.nodes[0];
    if (raw::abi(0) != 2 || raw::abi(1) != raw::Node::size || raw::abi(2) != raw::Node::alignment || raw::abi(3) != raw::Style::size ||
        raw::abi(4) != (uptr)&scratch.nodes[0].style-base || raw::abi(5) != (uptr)&scratch.nodes[0].style.width-base ||
        raw::abi(6) != (uptr)&scratch.nodes[0].style.padding-base || raw::abi(7) != (uptr)&scratch.nodes[0].style.column_start-base ||
        raw::abi(8) != raw::Measurement::size || raw::abi(9) != raw::Space::size || raw::abi(10) != raw::Bounds::size || raw::abi(11)!=raw::Track::size || raw::abi(12)!=raw::Tracks::size ||
        raw::abi(13)!=(uptr)&scratch.nodes[0].style.grid_columns-base || raw::abi(14)!=(uptr)&scratch.nodes[0].style.justify_self-base || raw::abi(15)!=raw::BoxBounds::size ||
        raw::abi(16)!=(uptr)&scratch.bounds[0].content-(uptr)&scratch.bounds[0] || raw::abi(17)!=(uptr)&scratch.bounds[0].border-(uptr)&scratch.bounds[0] ||
        !cache_abi_matches(native_cache_abi(),(uint)((uptr)&scratch.metadata[0].width-(uptr)&scratch.metadata[0]))) return ly::ABI_MISMATCH~;
    foreach (index, node : nodes)
    {
        scratch.nodes[index]={node.parent,pack(node.style)};
        scratch.metadata[index]={(uint)node.measured,node.style.intrinsic.width,node.style.intrinsic.height};
    }
    raw::Space space={(uint)available.width.kind,(uint)available.height.kind,available.width.pixels,available.height.pixels};
    Invocation invocation={nodes,context,measure,options,{}};
    if(!cache.native){cache.native=raw::cache_create(1);if(!cache.native)return ly::BACKEND_FAILED~;}
    int code=raw::compute_cached(4,cache.native,&scratch.nodes[0],&scratch.metadata[0],(uint)nodes.len,&space,options.scale,(uint)options.snap,&invoke,&invocation,&scratch.bounds[0],(uint)nodes.len);
    if (invocation.error) return invocation.error~;
    if (code) return ly::BACKEND_FAILED~;
    foreach (index, node : nodes)
    {
        raw::BoxBounds box=scratch.bounds[index];
        raw::Bounds bounds=box.bounds;
        insets[index]={{box.content.left,box.content.top,box.content.right,box.content.bottom},{box.border.left,box.border.top,box.border.right,box.border.bottom}};
        output[index]={bounds.x,bounds.y,bounds.width,bounds.height};
    }
}
