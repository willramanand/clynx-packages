module ui::path;
fn void? stage_aa(Resource* source,AAKey key,AAPlan* plan) @private
{
    if(!valid_aa_key(key))return INVALID_PATH~;
    AAStorage* cache=&source.aa;
    if(cache.count>AA_CACHE_LIMIT || cache.bytes>AA_CACHE_BYTES)return INVALID_PATH~;
    if(cache.clock==ulong::max)return AA_IDENTITY_EXHAUSTED~;
    plan.source=source;plan.clock=cache.clock+1;
    foreach(i,&mask:cache.masks)
    {
        if(mask.alive && same_aa_key(mask.key,key))
        {
            if(cache.hits==ulong::max)return AA_IDENTITY_EXHAUSTED~;
            plan.mask=mask;plan.slot=(uint)i;return;
        }
    }
    if(cache.serial==ulong::max || cache.rasterizations==ulong::max)return AA_IDENTITY_EXHAUSTED~;
    plan.fresh=true;
    stage_aa_native(source.triangles,key,&plan.staged)!;
    plan.staged.serial=cache.serial+1;plan.staged.stamp=plan.clock;plan.staged.alive=true;plan.mask=&plan.staged;
    if(plan.staged.pixels.len>AA_CACHE_BYTES)return CAPACITY~;
    plan.count=cache.count;plan.bytes=cache.bytes;
    uint slot=AA_CACHE_LIMIT;
    foreach(i,mask:cache.masks)if(!mask.alive){slot=(uint)i;break;}
    while(slot==AA_CACHE_LIMIT || plan.bytes+plan.staged.pixels.len>AA_CACHE_BYTES)
    {
        uint victim=AA_CACHE_LIMIT;ulong stamp=ulong::max;
        foreach(i,mask:cache.masks)
        { if(mask.alive && !plan.evict[i] && mask.stamp<=stamp){stamp=mask.stamp;victim=(uint)i;} }
        if(victim==AA_CACHE_LIMIT)return CAPACITY~;
        plan.evict[victim]=true;plan.bytes-=cache.masks[victim].pixels.len;plan.count--;
        if(slot==AA_CACHE_LIMIT)slot=victim;
    }
    plan.slot=slot;plan.bytes+=plan.staged.pixels.len;plan.count++;
}
fn void commit_aa(AAPlan* plan) @private
{
    AAStorage* cache=&plan.source.aa;
    cache.clock=plan.clock;if(!cache.epoch)cache.epoch=1;
    if(plan.fresh)
    {
        foreach(i,evict:plan.evict)if(evict){mem::free(cache.masks[i].pixels);cache.masks[i]={};}
        cache.masks[plan.slot]=plan.staged;plan.staged.pixels={};
        cache.serial=cache.masks[plan.slot].serial;cache.count=plan.count;cache.bytes=plan.bytes;cache.rasterizations++;
    }
    else { cache.masks[plan.slot].stamp=plan.clock;cache.hits++; }
}
