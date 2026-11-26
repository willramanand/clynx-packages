module ui::elements;
import ui::views @public,ui::dynamic @public,gpui @public;
fn bool? begin_cache_callback(State* state,uint index,gpui::DependencyReadObserver* observer) @private
{
    bool observed=false;
    foreach(root,&node : state.nodes[:state.node_count])if(node.cache.data && !node.cache.hit && cache_descendant(state,(uint)root,index))observed=true;
    if(state.text_bound)
    {
        state.callback_text_start[index]=text_use_start(state)!;
        state.callback_text_active[index]=true;
    }
    defer catch state.callback_text_active[index]=false;
    if(observed)gpui::begin_dependency_reads(state.owner.app,observer)!;
    return observed;
}
fn void? end_cache_callback(State* state,uint index,gpui::DependencyReadObserver* observer,bool observed) @private
{
    if(observed)gpui::end_dependency_reads(state.owner.app,observer)!;
    if(state.callback_text_active[index])
    {
        state.callback_text_active[index]=false;
        text_use_end(state,&state.nodes[index],state.callback_text_start[index])!;
    }
    if(!observed)return;
    foreach(root,&node : state.nodes[:state.node_count])
    {
        if(!node.cache.data || node.cache.hit || !cache_descendant(state,(uint)root,index))continue;
        if(catch gpui::merge_dependencies(&node.cache.reads,&observer.reads))node.cache.unsupported=true;
        node.cache.changed|=observer.changed || observer.failed;
        node.cache.volatile_read|=observer.volatile_read;
    }
}
