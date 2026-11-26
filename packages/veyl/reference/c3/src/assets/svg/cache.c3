// Original C3 cache over the selected parsed GPUI SVG/AssetSource contracts.
// Source/document/raster owners remain explicit; no async task or Arc claim.
module svg;
import assets @public, image @public, platform;
excuse { CACHE_CLOSED, CACHE_MOVED, CACHE_BUSY, INVALID_CACHE }
struct CacheLimits { uint documents,rasters; }
struct CacheStats { ulong hits,loads,parses,rasters,evictions; }
struct CachedDocument @private { assets::Name name; Document owner; ulong used; }
struct CachedRaster @private { assets::Name name; image::Size size; Mode mode; image::Owner owner; ulong used; }
struct Cache
{
    Cache* anchor;
    uint thread;
    bool closed,busy;
    assets::Source source;
    Registry* documents;
    image::Registry* images;
    assets::Registry blobs;
    CachedDocument[] docs;
    CachedRaster[] rasters;
    ulong clock;
    CacheStats statistics;
}
fn void? cache_ok(Cache* cache,bool stores=true) @private
{
    if (!cache || !cache.anchor || cache.closed) return CACHE_CLOSED~;
    if (cache.anchor != cache) return CACHE_MOVED~;
    if (cache.thread != platform::thread_id()) return WRONG_THREAD~;
    if (cache.busy) return CACHE_BUSY~;
    (void)assets::source_resource(cache.source)!;
    if (stores) { registry_ok(cache.documents)!; image::registry_ok(cache.images)!; }
}
fn void bump(ulong* counter) @private { if (*counter<ulong::max) *counter=*counter+1; }
fn void? Cache.init(&self,assets::Source source,Registry* documents,image::Registry* images,CacheLimits limits={16,32})
{
    if (self.anchor) return ALREADY_INITIALIZED~;
    if (!limits.documents || !limits.rasters || limits.documents>32 || limits.rasters>32) return INVALID_CACHE~;
    registry_ok(documents)!; image::registry_ok(images)!;
    assets::Source pin=source.clone()!; defer catch pin.release()!!;
    CachedDocument[] docs=mem::new_array(CachedDocument,limits.documents); defer catch mem::free(docs);
    CachedRaster[] rasters=mem::new_array(CachedRaster,limits.rasters); defer catch mem::free(rasters);
    self.blobs.init()!;
    self.anchor=self; self.thread=platform::thread_id(); self.source=pin.take();
    self.documents=documents; self.images=images; self.docs=docs; self.rasters=rasters;
}
fn int document_index(Cache* cache,assets::Name name) @private
{
    foreach (i,entry : cache.docs) if (entry.owner.registry && entry.name.equals(name)) return (int)i;
    return -1;
}
fn int raster_index(Cache* cache,assets::Name name,image::Size size,Mode mode) @private
{
    foreach (i,entry : cache.rasters)
    {
        if (entry.owner.registry && entry.name.equals(name) && entry.size.width == size.width && entry.size.height == size.height && entry.mode == mode) return (int)i;
    }
    return -1;
}
fn uint document_slot(Cache* cache) @private
{
    uint oldest=0;
    foreach (i,entry : cache.docs)
    {
        if (!entry.owner.registry) return (uint)i;
        if (entry.used<cache.docs[oldest].used) oldest=(uint)i;
    }
    return oldest;
}
fn uint raster_slot(Cache* cache,int evicted_document) @private
{
    uint oldest=0;
    foreach (i,entry : cache.rasters)
    {
        if (!entry.owner.registry || (evicted_document>=0 && entry.name.equals(cache.docs[evicted_document].name))) return (uint)i;
        if (entry.used<cache.rasters[oldest].used) oldest=(uint)i;
    }
    return oldest;
}
fn void drop_raster(Cache* cache,uint index,bool eviction) @private
{
    if (!cache.rasters[index].owner.registry) return;
    cache.rasters[index].owner.release()!!; cache.rasters[index]={};
    if (eviction) bump(&cache.statistics.evictions);
}
fn void drop_document(Cache* cache,uint index,bool eviction) @private
{
    if (!cache.docs[index].owner.registry) return;
    assets::Name name=cache.docs[index].name;
    foreach (i,entry : cache.rasters) if (entry.owner.registry && entry.name.equals(name)) drop_raster(cache,(uint)i,eviction);
    cache.docs[index].owner.release()!!; cache.docs[index]={};
    if (eviction) bump(&cache.statistics.evictions);
}
fn void drop_entries(Cache* cache) @private
{
    for (sz i=cache.rasters.len;i>0;i--) drop_raster(cache,(uint)(i-1),false);
    for (sz i=cache.docs.len;i>0;i--) drop_document(cache,(uint)(i-1),false);
}
fn image::Owner? Cache.rasterize(&self,String path,image::Size size,Mode mode=Mode.COLOR)
{
    cache_ok(self)!;
    assets::Name name=assets::name(path)!;
    if (!size.width || !size.height || size.width>image::MAX_DIMENSION || size.height>image::MAX_DIMENSION || mode<Mode.COLOR || mode>Mode.ALPHA) return INVALID_SVG~;
    if (self.clock == ulong::max) return assets::SERIAL_EXHAUSTED~;
    self.busy=true; defer self.busy=false;
    int d=document_index(self,name); int r=raster_index(self,name,size,mode);
    ulong stamp=self.clock+1;
    if (r>=0)
    {
        if (d<0) return INVALID_CACHE~;
        image::Owner result=self.rasters[r].owner.clone()!;
        self.rasters[r].used=stamp; self.docs[d].used=stamp; self.clock=stamp;
        bump(&self.statistics.hits); return result;
    }
    Document candidate;
    defer { if (candidate.registry) candidate.release()!!; }
    if (d<0)
    {
        bump(&self.statistics.loads);
        assets::Blob bytes=self.source.load(&self.blobs,path)!; defer bytes.release()!!;
        bump(&self.statistics.parses);
        candidate=parse(self.documents,(String)assets::blob_resource(bytes)!.bytes)!;
    }
    Document document=d>=0 ? self.docs[d].owner : candidate;
    bump(&self.statistics.rasters);
    image::Owner raster=document.rasterize(self.images,size,mode)!;
    defer { if (raster.registry) raster.release()!!; }
    image::Owner result=raster.clone()!;
    // All fallible source/parse/raster/caller-lease admissions precede eviction.
    uint slot=d>=0 ? (uint)d : document_slot(self);
    int evicted=d<0 && self.docs[slot].owner.registry ? (int)slot : -1;
    uint image_slot=raster_slot(self,evicted);
    if (d<0)
    {
        drop_document(self,slot,true);
        self.docs[slot]={name,candidate.take(),stamp};
    }
    else { self.docs[slot].used=stamp; }
    drop_raster(self,image_slot,true);
    self.rasters[image_slot]={name,size,mode,raster.take(),stamp};
    self.clock=stamp;
    return result;
}
fn bool? Cache.invalidate(&self,String path)
{
    cache_ok(self)!; assets::Name name=assets::name(path)!;
    self.busy=true; defer self.busy=false;
    int index=document_index(self,name);
    if (index<0) return false;
    drop_document(self,(uint)index,false); return true;
}
fn void? Cache.clear(&self)
{
    cache_ok(self,false)!;
    self.busy=true; defer self.busy=false;
    drop_entries(self);
}
fn CacheStats? Cache.stats(&self) { cache_ok(self,false)!; return self.statistics; }
fn void? Cache.close(&self)
{
    if (!self.anchor) return CACHE_CLOSED~;
    if (self.anchor != self) return CACHE_MOVED~;
    if (self.thread != platform::thread_id()) return WRONG_THREAD~;
    if (self.closed) return;
    cache_ok(self,false)!;
    // This internal registry never exports a borrowed blob owner to clients.
    self.blobs.leases.close()!;
    self.closed=true;
    drop_entries(self); mem::free(self.rasters); mem::free(self.docs);
    self.rasters={}; self.docs={}; self.blobs.close()!;
    assets::Source source=self.source.take();
    source.release()!; // User disposer is last, after the closed tombstone is visible.
}
fn void Cache.dispose(&self) { if (self.anchor && !self.closed) self.close()!!; }
