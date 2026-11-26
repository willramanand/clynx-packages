module ui::views;
fn bool valid_cache_pieces(CacheSnapshot* snapshot) @private
{
    if(!snapshot || !snapshot.pieces.len || snapshot.pieces.len>snapshot.nodes.len || snapshot.packets.quads.len>CACHE_QUAD_LIMIT)return false;
    uint end;
    foreach(index,piece:snapshot.pieces)
    {
        if(piece.node>=snapshot.nodes.len || piece.start!=end || piece.count>snapshot.packets.quads.len-end)return false;
        if((!index && piece.node) || (index && (!piece.node || !snapshot.nodes[piece.node].value.deferred.enabled)))return false;
        for(sz prior=0;prior<index;prior++)if(snapshot.pieces[prior].node==piece.node)return false;
        end+=piece.count;
    }
    return end==snapshot.packets.quads.len;
}
