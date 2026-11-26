// Selected GPUI AssetSource load/list contract; Zed Industries, Apache-2.0.
// Private erasure and checked main-thread callback scopes are original C3 code.
module assets;
import ownership, ownership::lease @public, platform, libc;
enum CallKind @private { LOAD, LIST }
struct Call @private
{
    CallKind kind;
    Registry* blobs;
    Blob result;
    bool written,failed;
    Name[] names;
    uint count;
}
alias ErasedLoad @private=fn bool?(void*,Name,LoadContext);
alias ErasedList @private=fn void?(void*,Name,ListContext);
alias ErasedDrop @private=fn void(void*);
struct SourceOps @private { ErasedLoad load; ErasedList list; ErasedDrop drop; }
struct SourceResource @private { void* payload; SourceOps ops; }
fn void SourceResource.dispose(&self) { if (self.ops.drop) self.ops.drop(self.payload); *self={}; }
alias SourceLeases=lease::Registry{SourceResource};
alias SourceOwner=lease::Owner{SourceResource};
alias SourceToken=lease::Weak{SourceResource};
struct SourceRegistry
{
    SourceRegistry* anchor;
    SourceLeases leases;
    uint thread;
    bool closed;
    ulong serial;
    Call* call;
}
struct Source { SourceRegistry* registry; SourceOwner token; }
struct WeakSource { SourceRegistry* registry; SourceToken token; }
struct LoadContext { SourceRegistry* registry; ulong registry_identity,serial; }
struct ListContext { SourceRegistry* registry; ulong registry_identity,serial; }
struct SourceScope @private { Source pin; SourceResource* value; Call* call; }
fn void? source_registry_ok(SourceRegistry* registry) @private
{
    if (!registry || !registry.anchor || registry.closed) return REGISTRY_CLOSED~;
    if (registry.anchor != registry) return REGISTRY_MOVED~;
    if (registry.thread != platform::thread_id()) return WRONG_THREAD~;
}
fn SourceResource*? source_resource(Source source) @private
{
    if (!source.registry) return ownership::STALE_HANDLE~;
    source_registry_ok(source.registry)!;
    if (source.token.registry != &source.registry.leases) return ownership::STALE_HANDLE~;
    return lease::access{SourceResource}(source.token);
}
fn void? SourceRegistry.init(&self)
{ if (self.anchor) return ALREADY_INITIALIZED~; self.anchor=self; self.thread=platform::thread_id(); }
fn void? SourceRegistry.close(&self)
{
    source_registry_ok(self)!;
    if (self.call) return BUSY~;
    self.leases.close()!; self.closed=true;
}
fn Source? register_source(SourceRegistry* registry,void* payload,SourceOps ops) @private
{
    source_registry_ok(registry)!;
    if (registry.call) return BUSY~;
    if (!ops.load || !ops.list) return INVALID_PROVIDER~;
    return {registry,registry.leases.new({payload,ops})!};
}
fn Source? Source.clone(self) { (void)source_resource(self)!; return {self.registry,self.token.clone()!}; }
fn Source Source.take(&self) { Source result=*self; *self={}; return result; }
fn void? Source.release(&self) { (void)source_resource(*self)!; self.token.release()!; *self={}; }
fn void Source.dispose(&self) { if (self.registry) self.release()!!; }
fn WeakSource? Source.downgrade(self) { (void)source_resource(self)!; return {self.registry,self.token.downgrade()!}; }
fn Source? WeakSource.upgrade(self)
{
    if (!self.registry) return ownership::STALE_HANDLE~;
    source_registry_ok(self.registry)!;
    if (self.token.registry != &self.registry.leases) return ownership::STALE_HANDLE~;
    return {self.registry,self.token.upgrade()!};
}
fn SourceScope? begin(Source source,CallKind kind,Registry* blobs=null) @private
{
    SourceResource* value=source_resource(source)!;
    SourceRegistry* registry=source.registry;
    if (registry.call) return BUSY~;
    if (registry.serial == ulong::max) return SERIAL_EXHAUSTED~;
    Source pin=source.clone()!;
    Call* call=mem::new(Call); call.kind=kind; call.blobs=blobs;
    if (kind == CallKind.LIST) call.names=mem::new_array(Name,LIST_CAPACITY);
    registry.serial++; registry.call=call;
    return {pin,value,call};
}
fn void end(SourceScope scope) @private
{
    scope.pin.registry.call=null;
    if (scope.call.result.registry) scope.call.result.release()!!;
    mem::free(scope.call.names); mem::free(scope.call);
    // User disposal is last: saved contexts have expired before any reentry.
    scope.pin.release()!!;
}
fn Call*? call_for(SourceRegistry* registry,ulong identity,ulong serial,CallKind kind) @private
{
    if (!registry || !serial) return STALE_SCOPE~;
    source_registry_ok(registry)!;
    if (registry.leases.identity != identity || registry.serial != serial || !registry.call || registry.call.kind != kind) return STALE_SCOPE~;
    return registry.call;
}
fn void? LoadContext.write(self,char[] bytes)
{
    Call* call=call_for(self.registry,self.registry_identity,self.serial,CallKind.LOAD)!;
    defer catch call.failed=true;
    if (call.written) return INVALID_PROVIDER~;
    call.result=assets::bytes(call.blobs,bytes)!; call.written=true;
}
fn void? LoadContext.clone_blob(self,Blob blob)
{
    Call* call=call_for(self.registry,self.registry_identity,self.serial,CallKind.LOAD)!;
    defer catch call.failed=true;
    if (call.written || blob.registry != call.blobs) return INVALID_PROVIDER~;
    call.result=blob.clone()!; call.written=true;
}
fn void? ListContext.add(self,String path)
{
    Call* call=call_for(self.registry,self.registry_identity,self.serial,CallKind.LIST)!;
    defer catch call.failed=true;
    Name name=assets::name(path)!;
    if (call.count == LIST_CAPACITY) return CAPACITY~;
    foreach (prior : call.names[:call.count]) if (prior.equals(name)) return INVALID_PROVIDER~;
    call.names[call.count++]=name;
}
fn Blob? Source.load(self,Registry* registry,String path)
{
    registry_ok(registry)!;
    Name name=assets::name(path)!;
    SourceScope scope=begin(self,CallKind.LOAD,registry)!; defer end(scope);
    bool found=scope.value.ops.load(scope.value.payload,name,{self.registry,self.registry.leases.identity,self.registry.serial})!;
    if (scope.call.failed || found != scope.call.written) return INVALID_PROVIDER~;
    if (!found) return MISSING~;
    return scope.call.result.take();
}
fn uint? Source.list(self,String prefix,Name[] output)
{
    Name path=make_name(prefix,true)!;
    SourceScope scope=begin(self,CallKind.LIST)!; defer end(scope);
    scope.value.ops.list(scope.value.payload,path,{self.registry,self.registry.leases.identity,self.registry.serial})!;
    if (scope.call.failed) return INVALID_PROVIDER~;
    uint count=scope.call.count;
    if (output.len<count) return CAPACITY~;
    for (uint i=1;i<count;i++)
    {
        Name value=scope.call.names[i]; uint cursor=i;
        while (cursor && before(value,scope.call.names[cursor-1]))
        { scope.call.names[cursor]=scope.call.names[cursor-1]; cursor--; }
        scope.call.names[cursor]=value;
    }
    for (uint i=0;i<count;i++) output[i]=scope.call.names[i];
    return count;
}
