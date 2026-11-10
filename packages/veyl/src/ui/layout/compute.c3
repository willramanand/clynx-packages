module ui::layout;
import std::math;
import ui::layout::backend @public;

struct ComputeNode @private { Style style; uint parent; bool measured; LayoutId id; }
alias MeasureCall @private = fn Size?(void* context, LayoutId id, Measurement input);
struct Candidate @private
{
    ComputeNode[NODE_LIMIT] nodes;
    Bounds[NODE_LIMIT] relative;
    Bounds[NODE_LIMIT] absolute;
    uint[NODE_LIMIT] indices;
    uint[NODE_LIMIT] depth;
    uint count;
}
fn bool valid_bounds(Bounds value) @private => math::is_finite(value.x) && math::is_finite(value.y) &&
    nonnegative(value.width) && nonnegative(value.height) &&
    math::abs((double)value.x+value.width) <= (double)math::FLOAT_MAX &&
    math::abs((double)value.y+value.height) <= (double)math::FLOAT_MAX;

fn void? compute(Engine engine, LayoutId root, SpaceSize available, void* context, MeasureCall measure) @private
{
    Data* data=access(engine)!;
    if (data.busy) return LAYOUT_BUSY~;
    Record* record=node(data,root)!;
    if (record.parent != uint::max) return NOT_ROOT~;
    available.validate()!;
    Engine pin=engine.clone()!; defer pin.release()!!;
    data.busy=true; defer data.busy=false;
    Candidate* candidate=mem::new(Candidate); defer mem::free(candidate);
    candidate.count=1; candidate.indices[0]=root.index;
    for (uint cursor=0; cursor < candidate.count; cursor++)
    {
        uint index=candidate.indices[cursor];
        Record* item=&data.nodes[index];
        if (item.measured && !measure) return MEASUREMENT_REQUIRED~;
        candidate.nodes[cursor].style=item.style;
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
    backend::calculate(candidate.nodes[:candidate.count],available,context,measure,candidate.relative[:candidate.count])!;
    for (uint index=0; index < candidate.count; index++)
    {
        Bounds value=candidate.relative[index];
        if (!valid_bounds(value)) return INVALID_LAYOUT~;
        double x=value.x;
        double y=value.y;
        if (index > 0)
        {
            Bounds parent=candidate.absolute[candidate.nodes[index].parent];
            x+=parent.x; y+=parent.y;
        }
        if (!math::is_finite(x) || !math::is_finite(y) || math::abs(x) > (double)math::FLOAT_MAX || math::abs(y) > (double)math::FLOAT_MAX) return INVALID_LAYOUT~;
        candidate.absolute[index]={(float)x,(float)y,value.width,value.height};
        if (!valid_bounds(candidate.absolute[index])) return INVALID_LAYOUT~;
    }
    // No public geometry changes before every selected rectangle is admitted.
    for (uint index=0; index < candidate.count; index++)
    {
        Record* item=&data.nodes[candidate.indices[index]];
        item.relative=candidate.relative[index]; item.absolute=candidate.absolute[index];
        item.computed_revision=data.revision;
    }
}
fn void? Engine.compute(self, LayoutId root, SpaceSize available) => compute(self,root,available,null,null);
