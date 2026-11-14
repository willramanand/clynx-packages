// Original transactional candidate allocation, including post-prepaint appends.
module ui::elements;
// An early cached decoration pass cannot steal old identities from a later
// unresolved sibling (or an active ancestor that can still append children).
// Old paths absent from current unresolved ranges are reusable replacements.
fn bool cache_candidate_reserved(State* state,uint root,Path* path) @private
{
    if(root>=state.node_count || path_equals(&state.nodes[root].path,path) || path_ancestor(&state.nodes[root].path,path))return false;
    foreach(index,&node:state.nodes[:state.node_count])
    {
        if(!node.cache.data || node.cache.resolved || index==root || cache_descendant(state,root,(uint)index))continue;
        if(path_equals(&node.path,path) || path_ancestor(&node.path,path))return true;
    }
    return false;
}
// Committed alive slots indexed by path hash (open addressing, slot index + 1).
fn uint? build_slot_lookup(State* state) @private
{
    uint size=64;
    while (size < state.slot_capacity*2) size*=2;
    sz limit=slot_lookup_limit(state.limits);
    @stable_commit(state.slot_lookup,size,limit)!;
    @stable_clear(state.slot_lookup,size);
    uint mask=size-1;
    foreach (i,&slot : state.slots[:state.slot_capacity])
    {
        if (!slot.alive) continue;
        uint at=(uint)path_hash(&state.slot_paths[i]) & mask;
        while (state.slot_lookup[at]) at=(at+1) & mask;
        state.slot_lookup[at]=(uint)i+1;
    }
    return size;
}
fn uint? next_free_slot(State* state) @private
{
    while (true)
    {
        for (; state.slot_cursor < state.slot_capacity; state.slot_cursor++)
        {
            uint i=state.slot_cursor;
            if (state.candidate[i].alive || state.reserved_candidates[i] || state.issued[i] == ulong::max) continue;
            return i;
        }
        grow_slot_domain(state,state.slot_capacity+1)!;
    }
}
fn void? prepare_candidates(Frame frame,uint scope_root=uint::max) @private
{
    State* state=validate_frame(frame)!;
    if (!state.candidate_started)
    {
        // Reservation predicates scan nodes; skip them when no node can reserve.
        bool decorations=false; bool caches=false;
        foreach (&node : state.nodes[:state.node_count])
        {
            decorations|=node.uniform_deco_root && !node.uniform_deco_ready;
            caches|=node.cache.data && !node.cache.resolved;
        }
        state.candidate[:state.slot_capacity]=state.slots[:state.slot_capacity];
        foreach (i,&slot : state.candidate[:state.slot_capacity])
        {
            state.reserved_candidates[i]=slot.alive && ((decorations && pending_decoration_path(state,&state.slot_paths[i])) ||
                (caches && cache_candidate_reserved(state,scope_root,&state.slot_paths[i])));
            slot.alive=false;
            state.candidate_fresh[i]=false;
        }
        foreach (&node : state.nodes[:state.node_count]) node.id={};
    }
    state.slot_cursor=0;
    // Match all committed paths before allocating any new generations. Pending
    // decoration descendants keep their slots reserved across intermediate passes.
    uint size=build_slot_lookup(state)!;
    uint mask=size-1;
    foreach (&node : state.nodes[:state.node_count])
    {
        if (node.id.slot) continue;
        for (uint at=(uint)path_hash(&node.path) & mask; state.slot_lookup[at]; at=(at+1) & mask)
        {
            uint i=state.slot_lookup[at]-1;
            if (state.candidate[i].alive || !path_equals(&state.slot_paths[i],&node.path)) continue;
            state.candidate[i]=state.slots[i];
            state.reserved_candidates[i]=false;
            node.id={frame.tree.identity,state.slots[i].generation,i+1};
            break;
        }
    }
    bool reserving=false;
    foreach (&reserved : state.reserved_candidates[:state.slot_capacity]) if (*reserved) { reserving=true; break; }
    if (reserving)
    {
        foreach (i,&reserved : state.reserved_candidates[:state.slot_capacity])
        {
            if (*reserved && !pending_decoration_path(state,&state.slot_paths[i]) && !cache_candidate_reserved(state,scope_root,&state.slot_paths[i])) *reserved=false;
        }
    }
    foreach (&node : state.nodes[:state.node_count])
    {
        if (node.id.slot) continue;
        // The slot cap faults CAPACITY inside grow_slot_domain; a failed page
        // commit keeps its own fault (OUT_OF_MEMORY) instead of reading as a cap.
        uint found=next_free_slot(state)!;
        Slot* slot=&state.candidate[found];
        *slot={.generation=++state.issued[found],.alive=true};
        state.candidate_fresh[found]=true;
        node.id={frame.tree.identity,slot.generation,found+1};
    }
    state.candidate_started=true;
}
