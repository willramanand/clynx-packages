// Original C3 adaptation of pinned GPUI list cache invalidation/splicing.
// Candidate copies contain only values; publication swaps one owned allocation.
module ui::list;
import gpui;
import ownership::lease @public;

fn Data*? edit(Data* previous) @private
{
    if (previous.revision == ulong::max) return GENERATION_EXHAUSTED~;
    Data* candidate=mem::new(Data); *candidate=*previous;
    candidate.revision++;
    return candidate;
}
fn Data*? write_access(State state) @private
{
    Data* result=access(state)!;
    Resource* resource=lease::access{Resource}(state.token)!;
    if (resource.captured || resource.delivering) return FRAME_BUSY~;
    return result;
}
fn void? publish(State state, Data* candidate) @private
{
    rebuild(candidate)!;
    state.registry.app.invalidate()!;
    Resource* resource=lease::access{Resource}(state.token)!;
    mem::free(resource.data); resource.data=candidate;
}
fn void? reset(State state, uint count, bool hinted, float height) @private
{
    Data* old=write_access(state)!;
    if (count > ITEM_LIMIT) return CAPACITY~;
    if (hinted && !valid_size({0,height})) return INVALID_SIZE~;
    if ((ulong)count > ulong::max-old.serial) return GENERATION_EXHAUSTED~;
    Data* candidate=edit(old)!; defer catch mem::free(candidate);
    candidate.count=count; candidate.items={};candidate.behavior={}; candidate.reset_revision=candidate.revision; candidate.layout_known=false;
    for (uint i=0;i<count;i++)
    {
        candidate.serial++;
        candidate.items[i]={{candidate.serial},{0,hinted ? height : 0},hinted,false};
    }
    publish(state,candidate)!;
}
fn void? State.reset(self, uint count) => reset(self,count,false,0);
fn void? State.reset_with_uniform_height(self, uint count, float height) => reset(self,count,true,height);
fn void? splice_rows(State self,uint first,uint end,uint count,gpui::WeakFocusHandle[] focuses) @private
{
    Data* old=write_access(self)!; valid_range(old,first,end)!;
    ulong next=(ulong)old.count-(ulong)(end-first)+(ulong)count;
    if (next > ITEM_LIMIT) return CAPACITY~;
    if ((ulong)count > ulong::max-old.serial) return GENERATION_EXHAUSTED~;
    if (first == end && !count) return;
    Data* candidate=edit(old)!; defer catch mem::free(candidate);
    candidate.count=(uint)next; candidate.items={};candidate.behavior={};
    for (uint i=0;i<first;i++){candidate.items[i]=old.items[i];candidate.behavior[i]=old.behavior[i];}
    for (uint i=0;i<count;i++)
    {
        candidate.serial++; candidate.items[first+i]={{candidate.serial},{},false,false};
        if(focuses.len)candidate.behavior[first+i].focus=focuses[i];
    }
    for (uint i=end;i<old.count;i++){candidate.items[first+count+i-end]=old.items[i];candidate.behavior[first+count+i-end]=old.behavior[i];}
    publish(self,candidate)!;
}
fn void? State.cache_measurements(self, uint first, Size[] sizes, bool ready=true)
{
    Data* old=write_access(self)!;
    if (first > old.count || sizes.len > (sz)(old.count-first)) return INVALID_RANGE~;
    foreach (size : sizes) if (!valid_size(size)) return INVALID_SIZE~;
    if (!sizes.len) return;
    Data* candidate=edit(old)!; defer catch mem::free(candidate);
    foreach (i,size : sizes)
    {
        Item* item=&candidate.items[first+i]; item.size=size; item.known=true; item.measured=ready;
    }
    publish(self,candidate)!;
}
fn void? State.remeasure_items(self,uint first,uint end,AnchorMode anchor=AnchorMode.ABSOLUTE)
{remeasure_range(self,first,end,anchor)!;}
fn void? State.remeasure(self)
{Data* data=access(self)!;remeasure_range(self,0,data.count,AnchorMode.PROPORTIONAL)!;}
// Pinned with_uniform_item_height preserves every known size (including a
// measured one) as an unmeasured hint and fills only entirely unknown items.
fn void? State.hint_uniform_height(self, float height)
{
    Data* old=write_access(self)!;
    if (!valid_size({0,height})) return INVALID_SIZE~;
    if (!old.count) return;
    Data* candidate=edit(old)!; defer catch mem::free(candidate);
    for (uint i=0;i<candidate.count;i++)
    {
        Item* item=&candidate.items[i];
        if (!item.known) { item.known=true; item.size={0,height}; }
        item.measured=false;
    }
    publish(self,candidate)!;
}
