// Original transactional candidate allocation, including post-prepaint appends.
module ui::elements;
fn void? prepare_candidates(Frame frame) @private
{
    State* state=validate_frame(frame)!;
    if (!state.candidate_started)
    {
        state.candidate=state.slots;
        foreach (i,&slot : state.candidate)
        {
            state.reserved_candidates[i]=slot.alive && pending_decoration_path(state,slot.path);
            slot.alive=false;
        }
        foreach (&node : state.nodes[:state.node_count]) node.id={};
    }
    // Match all committed paths before allocating any new generations. Pending
    // decoration descendants keep their slots reserved across intermediate passes.
    foreach (&node : state.nodes[:state.node_count])
    {
        if (node.id.slot) continue;
        foreach (i,slot : state.slots)
        {
            if (!slot.alive || state.candidate[i].alive || !path_equals(slot.path,node.path)) continue;
            state.candidate[i]=slot;
            state.reserved_candidates[i]=false;
            node.id={frame.tree.identity,slot.generation,(uint)i+1};
            break;
        }
    }
    foreach (i,&reserved : state.reserved_candidates)
    {
        if (*reserved && !pending_decoration_path(state,state.slots[i].path)) *reserved=false;
    }
    foreach (&node : state.nodes[:state.node_count])
    {
        if (node.id.slot) continue;
        bool assigned=false;
        foreach (i,&slot : state.candidate)
        {
            if (slot.alive || state.reserved_candidates[i] || state.issued[i] == ulong::max) continue;
            *slot={.path=node.path,.generation=++state.issued[i],.alive=true};
            node.id={frame.tree.identity,slot.generation,(uint)i+1}; assigned=true; break;
        }
        if (!assigned) return CAPACITY~;
    }
    state.candidate_started=true;
}
