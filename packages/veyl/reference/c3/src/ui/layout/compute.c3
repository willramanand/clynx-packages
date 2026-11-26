module ui::layout;
import std::math;
import ui::layout::backend @public;

// Metrics are resolved in device space; intrinsic is retained as a logical measure.
struct ComputeNode @private { Style style; uint parent; bool measured; LayoutId id; }
alias MeasureCall @private = fn Size?(void* context, LayoutId id, Measurement input);
// Private staging belongs to one checked Engine; clear retires IDs, not capacity.
struct Candidate @private
{
    ComputeNode[] nodes;
    Bounds[] relative;
    Bounds[] absolute;
    Bounds[] device;
    BoxInsets[] insets;
    uint[] indices;
    uint[] depth;
    uint count;
}
fn void Candidate.close(&self)
{
    mem::free(self.nodes.ptr);mem::free(self.relative.ptr);mem::free(self.absolute.ptr);
    mem::free(self.device.ptr);mem::free(self.insets.ptr);mem::free(self.indices.ptr);mem::free(self.depth.ptr);
    *self={};
}
fn void? Candidate.reserve(&self,uint required)
{
    $assert NODE_LIMIT<=sz::max/ComputeNode::size && NODE_LIMIT<=sz::max/Bounds::size &&
        NODE_LIMIT<=sz::max/BoxInsets::size && NODE_LIMIT<=sz::max/uint::size;
    if(!required || required>NODE_LIMIT)return CAPACITY~;
    if(self.nodes.len>=required)return;
    uint capacity=8;
    while(capacity<required){if(capacity>NODE_LIMIT/2){capacity=NODE_LIMIT;break;}capacity*=2;}
    // NODE_LIMIT bounds every element count and byte product below.
    self.close();
    self.nodes=mem::alloc_array(ComputeNode,capacity);
    self.relative=mem::alloc_array(Bounds,capacity);self.absolute=mem::alloc_array(Bounds,capacity);
    self.device=mem::alloc_array(Bounds,capacity);self.insets=mem::alloc_array(BoxInsets,capacity);
    self.indices=mem::alloc_array(uint,capacity);self.depth=mem::alloc_array(uint,capacity);
}
fn bool valid_bounds(Bounds value) @private => math::is_finite(value.x) && math::is_finite(value.y) &&
    nonnegative(value.width) && nonnegative(value.height) &&
    math::abs((double)value.x+value.width) <= (double)math::FLOAT_MAX &&
    math::abs((double)value.y+value.height) <= (double)math::FLOAT_MAX;

fn void? compute(Engine engine, LayoutId root, SpaceSize available, void* context, MeasureCall measure, LayoutOptions options) @private
{
    Data* data=access(engine)!;
    if (data.busy) return LAYOUT_BUSY~;
    Record* record=node(data,root)!;
    if (record.parent != uint::max) return NOT_ROOT~;
    available.validate()!; options.validate()!;
    SpaceSize device_available=device_space(available,options)!;
    Engine pin=engine.clone()!; defer pin.release()!!;
    data.busy=true; defer data.busy=false;
    Candidate* candidate=&data.candidate;candidate.reserve(data.count)!;
    // All selected entries are overwritten; the root depth must not survive a prior solve.
    candidate.count=1; candidate.indices[0]=root.index;candidate.depth[0]=0;
    for (uint cursor=0; cursor < candidate.count; cursor++)
    {
        uint index=candidate.indices[cursor];
        Record* item=&data.nodes[index];
        if (item.measured && !measure) return MEASUREMENT_REQUIRED~;
        candidate.nodes[cursor].style=resolve_style(item.style,options)!;
        candidate.nodes[cursor].measured=item.measured;
        candidate.nodes[cursor].id=id_for(data,index);
        if (cursor == 0) candidate.nodes[cursor].parent=uint::max;
        for (uint child=0; child < item.child_count; child++)
        {
            if (candidate.count == NODE_LIMIT || candidate.depth[cursor] == DEPTH_LIMIT) return CAPACITY~;
            uint next=candidate.count++;
            candidate.indices[next]=data.children[item.child_offset+child];
            candidate.nodes[next].parent=cursor;
            candidate.depth[next]=candidate.depth[cursor]+1;
        }
    }
    // Public rectangles remain transactional; discard native caches too if a
    // callback or subsequent coordinate admission fails after a native solve.
    defer catch data.native_cache.invalidate();
    backend::calculate(&data.native_cache,candidate.nodes[:candidate.count],device_available,context,measure,options,candidate.relative[:candidate.count],candidate.insets[:candidate.count])!;
    for (uint index=0; index < candidate.count; index++)
    {
        Bounds value=candidate.relative[index];
        if (!valid_bounds(value)) return INVALID_LAYOUT~;
        double x=value.x;
        double y=value.y;
        if (index > 0)
        {
            Bounds parent=candidate.device[candidate.nodes[index].parent];
            x+=parent.x; y+=parent.y;
        }
        if (!math::is_finite(x) || !math::is_finite(y) || math::abs(x) > (double)math::FLOAT_MAX || math::abs(y) > (double)math::FLOAT_MAX) return INVALID_LAYOUT~;
        Bounds device={(float)x,(float)y,value.width,value.height};
        if (!valid_bounds(device)) return INVALID_LAYOUT~;
        candidate.device[index]=device;
        float near_x=device.x;
        float near_y=device.y;
        float far_x=device.x+device.width;
        float far_y=device.y+device.height;
        if (options.snap)
        { near_x=half_toward_zero(near_x); near_y=half_toward_zero(near_y); far_x=half_toward_zero(far_x); far_y=half_toward_zero(far_y); }
        Bounds absolute={logical_length(near_x,options)!,logical_length(near_y,options)!,
            logical_length(far_x-near_x,options)!,logical_length(far_y-near_y,options)!};
        if (!valid_bounds(absolute)) return INVALID_LAYOUT~;
        BoxInsets box=candidate.insets[index];
        if(!nonnegative(box.content.left) || !nonnegative(box.content.top) || !nonnegative(box.content.right) || !nonnegative(box.content.bottom) ||
            !nonnegative(box.border.left) || !nonnegative(box.border.top) || !nonnegative(box.border.right) || !nonnegative(box.border.bottom))return INVALID_LAYOUT~;
        box.content={logical_length(box.content.left,options)!,logical_length(box.content.top,options)!,logical_length(box.content.right,options)!,logical_length(box.content.bottom,options)!};
        box.border={logical_length(box.border.left,options)!,logical_length(box.border.top,options)!,logical_length(box.border.right,options)!,logical_length(box.border.bottom,options)!};
        candidate.insets[index]=box;
        candidate.absolute[index]=absolute;
        Bounds relative=absolute;
        if (index > 0)
        { Bounds parent=candidate.absolute[candidate.nodes[index].parent]; relative.x-=parent.x; relative.y-=parent.y; }
        if (!valid_bounds(relative)) return INVALID_LAYOUT~;
        candidate.relative[index]=relative;
    }
    // No public geometry changes before every selected rectangle is admitted.
    for (uint index=0; index < candidate.count; index++)
    {
        Record* item=&data.nodes[candidate.indices[index]];
        item.relative=candidate.relative[index]; item.absolute=candidate.absolute[index]; item.insets=candidate.insets[index];
        item.computed_revision=data.revision;
    }
}
fn void? Engine.compute(self, LayoutId root, SpaceSize available, LayoutOptions options=DEFAULT_OPTIONS) => compute(self,root,available,null,null,options);
