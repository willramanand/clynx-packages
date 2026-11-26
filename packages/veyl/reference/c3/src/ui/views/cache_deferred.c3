// Source Window reuse_prepaint/deferred draw range transport, Zed Industries,
// Apache-2.0, f0d896f2c18a543335eb155f729d36b624695591. Current queues and paint
// priority remain the normal Tree algorithm; snapshot-local offsets carry pixels.
module ui::elements;
import ui::views @public,gpui @public;
alias cv=module ui::views;
fn cv::CacheSkip? capture_cache_pieces(State* state,uint root,cv::CacheSnapshot* output) @private
{
    // One range for the root plus one per captured deferred node (<= CACHE_NODE_LIMIT).
    cv::CacheRange[cv::CACHE_NODE_LIMIT+1] ranges;cv::CachePiece[cv::CACHE_NODE_LIMIT+1] pieces;uint count=1;uint total;
    CacheRecord* main=&state.nodes[root].cache;ranges[0]={main.first,main.last};
    if(main.first>main.last)return INVALID_ELEMENT~;
    total=main.last-main.first;pieces[0]={0,0,total};
    foreach(local,&saved:output.nodes)
    {
        if(!local || !saved.value.deferred.enabled)continue;
        uint source=state.node_count;
        foreach(index,&node:state.nodes[:state.node_count])if(path_equals(&node.path,&saved.value.path)){source=(uint)index;break;}
        if(source==state.node_count || count==ranges.len)return INVALID_ELEMENT~;
        NodeData* node=&state.nodes[source];CacheRecord* record=&node.cache;
        if(!node.deferred.prepared || record.first>record.last)return WRONG_PHASE~;
        uint length=record.last-record.first;
        if(total>cv::CACHE_QUAD_LIMIT || length>cv::CACHE_QUAD_LIMIT-total)return cv::CacheSkip.QUAD_BUDGET;
        ranges[count]={record.first,record.last};pieces[count++]={(uint)local,total,length};total+=length;
    }
    cv::CacheSkip skip=cv::capture_cache_ranges(state.staging,ranges[:count],&output.packets)!;
    if(skip!=cv::CacheSkip.NONE)return skip;
    output.pieces=mem::new_array(cv::CachePiece,count);foreach(index,piece:pieces[:count])output.pieces[index]=piece;
    return cv::CacheSkip.NONE;
}
fn void? restore_cache_piece(State* state,uint root,uint index,uint local,cv::CacheSnapshot* snapshot) @private
{
    CacheRecord* owner=&state.nodes[root].cache;
    foreach(piece:snapshot.pieces)
    {
        if(piece.node!=local)continue;
        if(piece.start>owner.replay.len || piece.count>owner.replay.len-piece.start)return INVALID_ELEMENT~;
        if(!local){owner.replay_count=piece.count;return;}
        CacheRecord* target=&state.nodes[index].cache;
        if(!state.nodes[index].deferred.enabled || target.data)return INVALID_ELEMENT~;
        target.replay=owner.replay[piece.start:piece.count];target.replay_count=piece.count;
        target.replay_only=true;target.replay_borrowed=true;return;
    }
    if(!local || state.nodes[index].deferred.enabled)return INVALID_ELEMENT~;
}
