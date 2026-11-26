// Original C3 behavioral adaptation of GPUI ListItem/summary/cache operations.
// Zed f0d896f2c18a543335eb155f729d36b624695591, elements/list.rs,
// blob 070d4b081eadd13fde1726792b01d557f1964653. No Rust source copied.
// Measurement index. Checked viewport authoring/query services live alongside
// variable lists; the bounded C3 owner/commit adaptations are in README.md.
module ui::list;
import std::math;

excuse { REGISTRY_CLOSED, INVALID_RANGE, INVALID_SIZE, UNKNOWN_HEIGHT, PRECISION, CAPACITY, GENERATION_EXHAUSTED, FRAME_BUSY }
const ITEM_LIMIT = 4096;
struct ItemId { ulong value; } // Model-local identity, never access authority.
fn bool ItemId.equals(self, ItemId other) => self.value == other.value;
struct Size { float width, height; }
struct Item { ItemId id; Size size; bool known, measured; }
struct Summary { uint count, measured, unknown; double height; float width; }
// Positive distance into the item, unlike elements::ScrollAnchor's signed edge.
struct Position { uint index; double offset; }
struct Entry @private { Summary summary; double minimum_quantum; }
struct Data @private
{
    Item[ITEM_LIMIT] items;
    RowBehavior[ITEM_LIMIT] behavior;
    Entry[ITEM_LIMIT*2] tree;
    uint count;
    ulong serial, revision, identity, reset_revision;
    float layout_width;
    bool layout_known, layout_unconstrained;
}
fn bool valid_size(Size value) @private => math::is_finite(value.width) && math::is_finite(value.height) && value.width >= 0 && value.height >= 0;
// Smallest binary unit in this positive finite float. Requiring the total's
// double spacing <= every unit makes all nonnegative cached-height sums exact.
// In particular, a positive row can remain visible yet lose its fractional
// height; checking just the smallest row's magnitude would miss that case.
fn double height_quantum(float height) @private
{
    uint bits=bitcast(height,uint); uint exponent=(bits>>23)&255;
    uint significand=bits&0x7fffff;
    if (exponent) significand|=0x800000;
    double quantum=bitcast((ulong)(exponent ? exponent+873 : 874)<<52,double);
    while (!(significand&1)) { significand>>=1; quantum*=2; }
    return quantum;
}
fn Entry join(Entry a, Entry b) @private
{
    Summary x=a.summary; Summary y=b.summary;
    return {{x.count+y.count,x.measured+y.measured,x.unknown+y.unknown,x.height+y.height,math::max(x.width,y.width)},
        !a.minimum_quantum ? b.minimum_quantum : !b.minimum_quantum ? a.minimum_quantum : math::min(a.minimum_quantum,b.minimum_quantum)};
}
fn void? rebuild(Data* data) @private
{
    data.tree={};
    for (uint i=0;i<data.count;i++)
    {
        Item item=data.items[i];
        data.tree[ITEM_LIMIT+i]={{1,item.measured ? 1 : 0,item.known ? 0 : 1,item.known ? (double)item.size.height : 0,item.known ? item.size.width : 0},
            item.known && item.size.height > 0 ? height_quantum(item.size.height) : 0};
    }
    for (uint i=ITEM_LIMIT-1;i;i--) data.tree[i]=join(data.tree[2*i],data.tree[2*i+1]);
    Entry total=data.tree[1];
    // Positive totals only. Explicit next-double bits avoid the pinned stdlib
    // double.nexthigher macro's bitcase typo. The toolchain remains untouched.
    if (total.minimum_quantum && bitcast(bitcast(total.summary.height,ulong)+1,double)-total.summary.height > total.minimum_quantum) return PRECISION~;
}
fn Entry range_entry(Data* data, uint first, uint end) @private
{
    Entry left, right;
    first+=ITEM_LIMIT; end+=ITEM_LIMIT;
    while (first < end)
    {
        if (first & 1) { left=join(left,data.tree[first]); first++; }
        if (end & 1) { end--; right=join(data.tree[end],right); }
        first/=2; end/=2;
    }
    return join(left,right);
}
fn void? valid_range(Data* data, uint first, uint end) @private
{
    if (first > end || end > data.count) return INVALID_RANGE~;
}
fn Summary? State.summary(self) => access(self)!.tree[1].summary;
fn ulong? State.revision(self) => access(self)!.revision;
fn Item? State.item(self, uint index)
{
    Data* data=access(self)!;
    if (index >= data.count) return INVALID_RANGE~;
    return data.items[index];
}
fn Summary? State.range_summary(self, uint first, uint end)
{
    Data* data=access(self)!; valid_range(data,first,end)!;
    return range_entry(data,first,end).summary;
}
fn uint? State.copy_items(self, uint first, uint end, Item[] output)
{
    Data* data=access(self)!; valid_range(data,first,end)!;
    if (output.len < (sz)(end-first)) return CAPACITY~;
    for (uint i=first;i<end;i++) output[i-first]=data.items[i];
    return end-first;
}
fn double? State.prefix_height(self, uint before)
{
    Summary result=self.range_summary(0,before)!;
    if (result.unknown) return UNKNOWN_HEIGHT~;
    return result.height;
}
fn Position? State.locate(self, double offset)
{
    Data* data=access(self)!; Summary summary=data.tree[1].summary;
    if (!math::is_finite(offset) || offset < 0 || offset > summary.height) return INVALID_RANGE~;
    if (summary.unknown) return UNKNOWN_HEIGHT~;
    if (offset == summary.height) return {data.count,0};
    uint node=1;
    while (node < ITEM_LIMIT)
    {
        double left=data.tree[node*2].summary.height;
        if (offset < left) { node*=2; }
        else { offset-=left; node=node*2+1; }
    }
    return {node-ITEM_LIMIT,offset};
}
fn double? State.pixel_offset(self, Position position)
{
    Data* data=access(self)!;
    if (position.index > data.count || !math::is_finite(position.offset) || position.offset < 0) return INVALID_RANGE~;
    if (position.index == data.count)
    {
        if (position.offset) return INVALID_RANGE~;
        return self.prefix_height(position.index);
    }
    Item item=data.items[position.index];
    if (!item.known) return UNKNOWN_HEIGHT~;
    if (position.offset > item.size.height) return INVALID_RANGE~;
    return self.prefix_height(position.index)!+position.offset;
}
