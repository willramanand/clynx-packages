module ui::list;
fn void? remeasure_range(State state,uint first,uint end,AnchorMode anchor) @private
{
    Data* old=write_access(state)!;valid_range(old,first,end)!;
    if((uint)anchor>1)return INVALID_RANGE~;
    if(first==end)return;
    Data* candidate=edit(old)!;defer catch mem::free(candidate);
    for(uint i=first;i<end;i++)
    {
        candidate.items[i].measured=false;
        candidate.behavior[i].remeasure_revision=candidate.revision;
        candidate.behavior[i].anchor=anchor;
    }
    publish(state,candidate)!;
}
fn void? State.splice(self,uint first,uint end,uint count)=>splice_rows(self,first,end,count,{});
