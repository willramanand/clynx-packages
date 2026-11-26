module ui::elements;
import ui::views @public,ui::dynamic @public,gpui @public,ui,gpu,image,text;
alias cv=module ui::views;
alias dyn=module ui::dynamic;
struct CacheRecord @private
{
    cv::CacheData* data; cv::CacheOwner pin;
    dyn::Description* description;
    cv::CacheSnapshot* pending;
    cv::CacheKey key; gpui::Dependencies reads;
    gpu::Quad[] replay;
    TextLayoutUse[] text_ranges;
    text::LineLayoutIndex text_index;
    ulong epoch; uint first,last,replay_count;
    bool resolved,hit,volatile_read,changed,unsupported,replay_only,replay_borrowed;
}
fn ComposeContext? begin_existing_composition(Frame frame,Node root) @private
{
    State* state=require_phase(frame,Phase.BUILD)!;(void)validate_node(frame,root)!;
    if(state.compose_depth==DEPTH)return CAPACITY~;
    if(state.compose_serial==ulong::max)return GENERATION_EXHAUSTED~;
    ulong serial=++state.compose_serial;state.compose_stack[state.compose_depth++]={serial,root.index};
    return {frame,serial,state.compose_depth};
}
fn dyn::Description*? capture_cache_description(Frame frame,Node parent,Element value) @private
{
    State* state=validate_frame(frame)!;
    foreach(sink : frame.tree.app.window_sinks)
    {
        if(sink.invalidate!=&cv::cache_invalidates)continue;
        cv::CacheRegistry* registry=sink.state;
        for(cv::CacheBuildScope* scope=registry.building;scope;scope=scope.previous)
        {
            if(scope.state!=state || (!path_equals(&state.nodes[scope.root].path,&state.nodes[parent.index].path) && !path_ancestor(&state.nodes[scope.root].path,&state.nodes[parent.index].path)))continue;
            return dyn::description(&registry.descriptions,value);
        }
    }
    return null;
}
fn bool cache_descendant(State* state,uint root,uint index) @private => root==index || path_ancestor(&state.nodes[root].path,&state.nodes[index].path);
fn void? restore_cache_nodes(Frame frame,uint root,cv::CacheSnapshot* snapshot) @private
{
    State* state=validate_frame(frame)!;
    uint[cv::CACHE_NODE_LIMIT] indices;indices[0]=root;
    foreach(local,&saved : snapshot.nodes)
    {
        uint index=root;
        if(local)
        {
            bool wrapper=state.uniform_wrapper;
            NodeData* parent=&state.nodes[indices[saved.parent]];
            if(parent.uniform || parent.uniform_deco_group || parent.uniform_deco_root)state.uniform_wrapper=true;
            defer state.uniform_wrapper=wrapper;
            Node added=frame.add({frame,indices[saved.parent]},saved.description.value)!;index=added.index;indices[local]=index;
        }
        NodeData* node=&state.nodes[index];
        // Preserve newly admitted checked owners, text/shadow arenas and links.
        CacheRecord cache=node.cache; Element style=node.style;
        ScrollHandle tracker=node.tracker; gpui::FocusHandle focus=node.focus_tracker;
        sz offset=node.text_offset;image::Run image_run=node.image_run;
        uint first=node.first_child;uint last=node.last_child;uint next=node.next_sibling;
        *node=saved.value;node.custom={};node.cache=cache;node.style=style;node.tracker=tracker;node.focus_tracker=focus;
        node.text_offset=offset;node.image_run=image_run;node.id={};
        node.first_child=first;node.last_child=last;node.next_sibling=next;
        replay_cache_context(frame,{frame,index},saved.named_context)!;
        restore_cache_piece(state,root,index,(uint)local,snapshot)!;
    }
    foreach(local,&saved:snapshot.nodes)
    {
        NodeData* node=&state.nodes[indices[local]];
        if(saved.value.uniform_deco_owner)node.uniform_deco_owner=indices[saved.value.uniform_deco_owner-1]+1;
        if(saved.value.uniform_deco_group_index)node.uniform_deco_group_index=indices[saved.value.uniform_deco_group_index-1]+1;
    }
    foreach(value : snapshot.namespaces)
    {
        // Candidates are a dense prefix of namespace_candidate_count entries.
        bool found=false;foreach(candidate : state.namespace_candidates[:state.namespace_candidate_count])if(candidate.alive && candidate.token==value.token)found=true;
        if(found)continue;
        if(state.namespace_candidate_count>=state.namespace_candidates.len)return CAPACITY~;
        state.namespace_candidates[state.namespace_candidate_count++]=value;
    }
}
fn cv::CacheSkip? snapshot_cache_nodes(State* state,uint root,cv::CacheSnapshot* output) @private
{
    // Snapshots hold at most CACHE_NODE_LIMIT nodes; source maps local -> node.
    uint count=0;uint[cv::CACHE_NODE_LIMIT] source;
    for(uint index=0;index<state.node_count;index++)if(cache_descendant(state,root,index))
    {
        if(count==cv::CACHE_NODE_LIMIT)return cv::CacheSkip.NODE_BUDGET;
        source[count++]=index;
    }
    for(uint index=0;index<count;index++)
    {
        NodeData* node=&state.nodes[source[index]];
        if(node.custom.post_layout || node.variable || node.variable_group || !cache_scroll_settled(state,node) || (!index && (node.anchored.enabled || node.deferred.enabled)) || !node.cache.description)return cv::CacheSkip.UNSUPPORTED;
        // A borrowed tooltip context would dangle once replayed from a snapshot.
        if(node.style.tooltip_context)return cv::CacheSkip.UNSUPPORTED;
    }
    output.nodes=mem::new_array(cv::CacheSavedNode,count);
    for(uint index=0;index<count;index++)
    {
        NodeData* node=&state.nodes[source[index]];
        dyn::Description* description=dyn::description(&state.nodes[root].cache.data.registry.descriptions,node.cache.description.value)!;
        output.nodes[index].value=*node;output.nodes[index].description=description;
        output.nodes[index].named_context=capture_cache_context(state,node)!;
        output.nodes[index].scroll=capture_cache_scroll(state,node)!;
        output.nodes[index].value.tracker_revision=0;output.nodes[index].value.tracker_keep=false;
        fault clear_error;output.nodes[index].value.tracker_error=clear_error;
        if(node.uniform)output.nodes[index].value.uniform_plan.offset={state.candidate[node.id.slot-1].offset_x,state.candidate[node.id.slot-1].offset};
        if(node.uniform_deco_owner)output.nodes[index].value.uniform_deco_owner=cache_local_index(source[:count],node.uniform_deco_owner-1)+1;
        if(node.uniform_deco_group_index)output.nodes[index].value.uniform_deco_group_index=cache_local_index(source[:count],node.uniform_deco_group_index-1)+1;
        output.nodes[index].value.context_index=0;
        output.nodes[index].value.custom={};output.nodes[index].value.cache={};
        output.nodes[index].value.deferred={.options=node.deferred.options,.enabled=node.deferred.enabled};
        output.nodes[index].value.tracker={};output.nodes[index].value.focus_tracker={};
        output.nodes[index].value.style.shadow_styles={};
        if(index)
        {
            uint parent=0;for(uint p=0;p<count;p++)if(state.nodes[source[p]].path.depth+1==node.path.depth && path_ancestor(&state.nodes[source[p]].path,&node.path)){parent=p;break;}
            output.nodes[index].parent=parent;
        }
    }
    // Two passes (count, then copy) instead of a node-limit-sized local array.
    uint namespaces=0;
    foreach(&value : state.namespace_candidates[:state.namespace_candidate_count])if(cache_namespace_used(output,value))namespaces++;
    output.namespaces=mem::new_array(Namespace,namespaces);
    uint written=0;
    foreach(&value : state.namespace_candidates[:state.namespace_candidate_count])if(cache_namespace_used(output,value))output.namespaces[written++]=*value;
    return cv::CacheSkip.NONE;
}
fn bool cache_namespace_used(cv::CacheSnapshot* output,Namespace* value) @private
{
    if(!value.alive)return false;
    foreach(&saved : output.nodes)for(uint d=0;d<saved.value.path.depth;d++)if(saved.value.path.namespaces[d]==value.token)return true;
    return false;
}
// Local snapshot index of a node index (the owner is always a captured descendant).
fn uint cache_local_index(uint[] source,uint node) @private
{
    foreach(local,index : source)if(index==node)return (uint)local;
    return 0;
}
