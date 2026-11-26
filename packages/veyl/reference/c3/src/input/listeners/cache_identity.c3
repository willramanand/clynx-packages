// Private checked cached-view identity; cloning creates another lease to the
// same immutable listener resource, not a new callback. GPUI view.rs reuse,
// Zed f0d896f2c18a543335eb155f729d36b624695591, Apache-2.0.
module input::listeners;
fn bool? same_cache_listeners(Set* a,Set* b) @private
{
    if(!a.valid()||!b.valid())return INVALID_LISTENER~;
    if(a.count!=b.count)return false;
    for(uint i=0;i<a.count;i++)if(access(a.items[i])! != access(b.items[i])!)return false;
    return true;
}
