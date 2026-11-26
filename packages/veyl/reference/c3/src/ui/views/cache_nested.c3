module ui::elements;
import ui::views @public,gpui @public;
alias cv=module ui::views;
fn bool missed_cache_ancestor(State* state,uint root) @private
{
    for(uint index=0;index<root;index++)
    {if(state.nodes[index].cache.data && !state.nodes[index].cache.hit && path_ancestor(&state.nodes[index].path,&state.nodes[root].path))return true;}
    return false;
}
fn void propagate_nested_cache_reads(State* state,uint root) @private
{
    CacheRecord* child=&state.nodes[root].cache;
    for(uint index=0;index<root;index++)
    {
        CacheRecord* parent=&state.nodes[index].cache;
        if(!parent.data || parent.hit || !path_ancestor(&state.nodes[index].path,&state.nodes[root].path))continue;
        if(catch gpui::merge_dependencies(&parent.reads,&child.reads))parent.unsupported=true;
        parent.changed|=child.changed;parent.volatile_read|=child.volatile_read || child.data.options.volatile_view;
        parent.unsupported|=child.unsupported;
    }
}
fn void gather_nested_cache_status(State* state,uint root) @private
{
    CacheRecord* parent=&state.nodes[root].cache;
    for(uint index=root+1;index<state.node_count;index++)
    {
        CacheRecord* child=&state.nodes[index].cache;
        if(!child.data || !path_ancestor(&state.nodes[root].path,&state.nodes[index].path))continue;
        if(catch gpui::merge_dependencies(&parent.reads,&child.reads))parent.unsupported=true;
        parent.changed|=child.changed || child.data.epoch!=child.epoch || child.data.saturated;
        parent.volatile_read|=child.volatile_read || child.data.options.volatile_view;
        parent.unsupported|=child.unsupported;
    }
}
fn cv::CacheSkip? capture_cache_children(State* state,uint root,cv::CacheSnapshot* output) @private
{
    CacheRecord* parent=&state.nodes[root].cache;uint count;
    for(uint index=root+1;index<state.node_count;index++)
    {
        CacheRecord* child=&state.nodes[index].cache;
        if(!child.data || !path_ancestor(&state.nodes[root].path,&state.nodes[index].path))continue;
        // Under the pinned refreshing policy all nested children miss. They
        // must stage a valid replacement before a parent can retain their work.
        if(!child.pending || child.hit || child.changed || child.data.epoch!=child.epoch)return cv::CacheSkip.UNSUPPORTED;
        if(cv::cache_reaches(child.data,parent.data)!)return cv::CacheSkip.UNSUPPORTED;
        count++;
    }
    if(count>cv::CACHE_NODE_LIMIT)return cv::CacheSkip.NODE_BUDGET;
    output.children=mem::new_array(cv::CacheChild,count);uint at;
    for(uint index=root+1;index<state.node_count;index++)
    {
        CacheRecord* child=&state.nodes[index].cache;
        if(!child.data || !path_ancestor(&state.nodes[root].path,&state.nodes[index].path))continue;
        cv::CacheOwner pin=child.pin.clone()!;
        output.children[at++]={child.data.registry,pin,child.epoch};
    }
    return cv::CacheSkip.NONE;
}
