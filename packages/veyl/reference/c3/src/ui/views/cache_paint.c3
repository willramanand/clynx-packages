module ui::elements;
import ui::views @public,ui::dynamic @public,gpui @public,gpu,ui;
fn bool? begin_cache_paint(State* state,uint index) @private
{
    CacheRecord* record=&state.nodes[index].cache;
    if(!record.data && !state.nodes[index].deferred.enabled && !record.replay_only)return false;
    record.first=(uint)state.staging.count;
    if(!record.hit && !record.replay_only)return false;
    if(record.replay_count>record.replay.len)return INVALID_ELEMENT~;
    if(record.replay_count>state.staging.quads.len-state.staging.count)return ui::SCENE_FULL~;
    foreach(quad : record.replay[:record.replay_count]){state.staging.quads[state.staging.count]=quad;state.staging.device_quads[state.staging.count++]=true;}
    replay_cache_metadata(state,index);
    record.last=(uint)state.staging.count;return true;
}
fn void end_cache_paint(State* state,uint index) @private
{if(state.nodes[index].cache.data || state.nodes[index].deferred.enabled)state.nodes[index].cache.last=(uint)state.staging.count;}
fn void? stage_cache_snapshots(State* state) @private
{
    // Descendants must establish retention before an ancestor pins their epochs.
    for(uint at=state.node_count;at>0;at--)
    {
        uint root=at-1;NodeData* node=&state.nodes[root];
        CacheRecord* record=&node.cache;if(!record.data || record.hit)continue;
        gather_nested_cache_status(state,root);
        ui::views::CacheData* data=record.data;
        if(data.options.volatile_view || record.volatile_read){data.skip=ui::views::CacheSkip.VOLATILE;continue;}
        if(record.changed || data.epoch!=record.epoch || data.saturated){data.skip=ui::views::CacheSkip.CHANGED_DURING_CAPTURE;continue;}
        if(record.unsupported){data.skip=ui::views::CacheSkip.UNSUPPORTED;continue;}
        ui::views::CacheSnapshot* candidate=mem::new(ui::views::CacheSnapshot);
        bool keep=false;defer {if(!keep)ui::views::drop_cache_snapshot(candidate);}
        candidate.key=record.key;candidate.reads=record.reads;
        ui::views::CacheSkip skip=snapshot_cache_nodes(state,(uint)root,candidate)!;
        if(skip==ui::views::CacheSkip.NONE)capture_cache_text(state,root,candidate)!;
        if(skip==ui::views::CacheSkip.NONE)skip=capture_cache_children(state,root,candidate)!;
        if(skip==ui::views::CacheSkip.NONE)skip=capture_cache_pieces(state,root,candidate)!;
        data.skip=skip;if(skip!=ui::views::CacheSkip.NONE)continue;
        record.pending=candidate;keep=true;
    }
}
