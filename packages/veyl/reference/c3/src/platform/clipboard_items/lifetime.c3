// Immutable items retain one encoded payload Blob. The explicit registry owns
// stable heap registries; even its largest item never becomes a stack aggregate.
module platform::clipboard::items;
import assets @public,ownership,ownership::lease @public,platform;
struct StoredEntry @private {EntryKind kind;ImageFormat format;uint offset,length,metadata_offset,metadata_length;bool has_metadata;uint path_count;uint[32] path_lengths;}
struct Resource @private {assets::Blob payload;StoredEntry[ENTRY_LIMIT] entries;uint count;}
fn void Resource.dispose(&self){self.payload.dispose();*self={};}
alias Leases @private=lease::Registry{Resource};
alias RawOwner @private=lease::Owner{Resource};
alias RawWeak @private=lease::Weak{Resource};
struct Registry {Registry* anchor;Leases* leases;assets::Registry* blobs;uint thread;bool closed;}
struct Item {Registry* registry;RawOwner token;}
struct WeakItem {Registry* registry;RawWeak token;}
fn void? registry_ok(Registry* registry) @private
{
    if(!registry||!registry.anchor||registry.closed)return REGISTRY_CLOSED~;
    if(registry.anchor!=registry)return REGISTRY_MOVED~;
    if(registry.thread!=platform::thread_id())return WRONG_THREAD~;
}
fn Resource*? resource(Item value) @private
{
    if(!value.registry)return ownership::STALE_HANDLE~;registry_ok(value.registry)!;
    if(value.token.registry!=value.registry.leases)return ownership::STALE_HANDLE~;
    return lease::access{Resource}(value.token);
}
fn void? Registry.init(&self)
{
    if(self.anchor)return ALREADY_INITIALIZED~;
    self.anchor=self;self.thread=platform::thread_id();self.leases=mem::new(Leases);self.blobs=mem::new(assets::Registry);self.blobs.init()!;
}
fn void? Registry.close(&self)
{
    registry_ok(self)!;self.leases.close()!;self.blobs.close()!;
    mem::free(self.blobs);mem::free(self.leases);self.blobs=null;self.leases=null;self.closed=true;
}
fn void Registry.dispose(&self){if(self.anchor&&!self.closed)self.close()!!;}
fn Item? Item.clone(self){(void)resource(self)!;return{self.registry,self.token.clone()!};}
fn Item Item.take(&self){Item result=*self;*self={};return result;}
fn void? Item.release(&self){(void)resource(*self)!;self.token.release()!;*self={};}
fn void Item.dispose(&self){if(self.registry)self.release()!!;}
fn WeakItem? Item.downgrade(self){(void)resource(self)!;return{self.registry,self.token.downgrade()!};}
fn Item? WeakItem.upgrade(self)
{if(!self.registry)return ownership::STALE_HANDLE~;registry_ok(self.registry)!;if(self.token.registry!=self.registry.leases)return ownership::STALE_HANDLE~;return{self.registry,self.token.upgrade()!};}
