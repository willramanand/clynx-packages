module ui::views;
import ui::elements @public,ui::dynamic @public,gpui @public,ui,gpu,ownership,ownership::lease @public;
alias el=module ui::elements;
alias dynamic=module ui::dynamic;
fn void? cache_registry_ok(CacheRegistry* registry) @private
{
    if (!registry || !registry.anchor || registry.closed) return REGISTRY_CLOSED~;
    if (registry.anchor!=registry) return ownership::REGISTRY_MOVED~;
    gpui::validate_app(registry.app)!;
    if (registry.app_identity!=registry.app.identity) return gpui::WRONG_APP~;
    if (registry.mutating) return CACHE_BUSY~;
}
fn CacheData*? cache_access(CachedView value) @private
{
    if (!value.registry) return ownership::STALE_HANDLE~;
    cache_registry_ok(value.registry)!;
    if (value.token.registry!=&value.registry.leases) return ownership::STALE_HANDLE~;
    return lease::access{CacheResource}(value.token)!.data;
}
fn void drop_cache_snapshot(CacheSnapshot* snapshot) @private
{
    if (!snapshot) return;
    foreach (&node : snapshot.nodes)
    {
        if (node.description) dynamic::drop_description(node.description);
        mem::free(node.named_context);mem::free(node.scroll);
    }
    foreach(&child:snapshot.children)if(child.pin.registry)child.pin.release()!!;
    mem::free(snapshot.children);mem::free(snapshot.pieces);mem::free(snapshot.text_ranges);
    snapshot.packets.dispose(); mem::free(snapshot.nodes); mem::free(snapshot.namespaces); mem::free(snapshot);
}
fn void CacheResource.dispose(&self)
{
    CacheData* data=self.data; CacheRegistry* registry=data.registry;
    bool prior=registry.mutating; registry.mutating=true; defer registry.mutating=prior;
    registry.entries[data.slot]=null; drop_cache_snapshot(data.snapshot); data.view.dispose(); mem::free(data); *self={};
}
fn void invalidate_cache_data(CacheData* data) @private
{ data.dirty=true; if (data.epoch==ulong::max) {data.saturated=true;} else {data.epoch++;} }
fn void cache_invalidates(void* payload,gpui::ChangeKind kind,gpui::EntityId entity,typeid global_type) @private
{
    CacheRegistry* registry=payload;
    foreach (data : registry.entries)
    {
        if (!data) continue;
        if (data.busy || kind==gpui::ChangeKind.ALL || (data.snapshot && gpui::matches_dependency(&data.snapshot.reads,kind,entity,global_type))) invalidate_cache_data(data);
    }
}
fn void? CacheRegistry.init(&self,gpui::App* app)
{
    gpui::validate_app(app)!;
    if (self.anchor) return gpui::ALREADY_INITIALIZED~;
    uint slot=64; foreach (i,sink : app.window_sinks) if (!sink.state) {slot=(uint)i;break;}
    if (slot==64) return gpui::CAPACITY~;
    self.descriptions.init(app)!; defer catch self.descriptions.close()!!;
    gpui::attach_resource(app)!;
    self.anchor=self; self.app=app; self.app_identity=app.identity; self.sink=slot;
    app.window_sinks[slot]={self,&cache_invalidates};
}
fn void? CacheRegistry.close(&self)
{
    cache_registry_ok(self)!;
    if (self.building) return CACHE_BUSY~;
    self.leases.close()!; self.descriptions.close()!;
    self.app.window_sinks[self.sink]={}; self.closed=true; gpui::detach_resource(self.app);
}
fn CachedView? CacheRegistry.cache_clone(&self,AnyView source,CacheOptions options={})
{
    cache_registry_ok(self)!;
    gpui::EntityId entity=source.validate()!;
    if (source.registry.app!=self.app) return gpui::WRONG_APP~;
    uint slot=64; foreach(i,data : self.entries) if (!data) {slot=(uint)i;break;}
    if (slot==64) return gpui::CAPACITY~;
    AnyView pin=source.clone()!; defer catch pin.dispose();
    CacheData* data=mem::new(CacheData); defer catch mem::free(data);
    *data={.registry=self,.view=pin,.entity=entity,.options=options,.dirty=true,.slot=slot};
    CacheOwner owner=self.leases.new((CacheResource){data})!; self.entries[slot]=data; return {self,owner};
}
fn CachedView CachedView.take(&self) {CachedView result=*self;*self={};return result;}
fn void? CachedView.release(&self)
{ CacheData* data=cache_access(*self)!; if(data.busy)return CACHE_BUSY~; self.token.release()!;*self={}; }
fn void CachedView.dispose(&self) {if(self.registry)self.release()!!;}
fn void? CachedView.clear(self)
{
    CacheData* data=cache_access(self)!;if(data.busy)return CACHE_BUSY~;
    invalidate_cache_data(data);CacheSnapshot* prior=data.snapshot;data.snapshot=null;data.bound_tree=0;data.bound_path={};
    data.registry.mutating=true;defer data.registry.mutating=false;drop_cache_snapshot(prior);
}
fn CacheInfo? CachedView.info(self)
{
    CacheData* data=cache_access(self)!; CacheSnapshot* snapshot=data.snapshot;
    return {.entity=data.entity,.hits=data.hits,.misses=data.misses,.renders=data.renders,.layouts=data.layouts,
        .nodes=snapshot ? (uint)snapshot.nodes.len : 0,.quads=snapshot ? (uint)snapshot.packets.quads.len : 0,
        .patch_bytes=snapshot ? (uint)snapshot.packets.bytes.len : 0,.valid=snapshot!=null,.dirty=data.dirty,
        .busy=data.busy,.bound=data.bound_tree!=0,.skip=data.skip};
}

// Explicit disposal marker for generic owned-value admission; never automatic.
fn void CacheRegistry.dispose(&self) { if(self.anchor && !self.closed)self.close()!!; }
