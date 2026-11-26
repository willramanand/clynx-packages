module assets;
import ownership, ownership::lease @public, platform, libc;
struct BlobResource @private { char[] bytes; ulong identity; uint thread; }
fn void BlobResource.dispose(&self)
{ if (self.thread != platform::thread_id()) libc::abort(); mem::free(self.bytes); *self={}; }
alias BlobLeases=lease::Registry{BlobResource};
alias BlobOwner=lease::Owner{BlobResource};
alias BlobToken=lease::Weak{BlobResource};
struct Registry { Registry* anchor; BlobLeases leases; uint thread; bool closed; }
struct Blob { Registry* registry; BlobOwner token; }
struct WeakBlob { Registry* registry; BlobToken token; }
ulong next_blob_identity=1;
fn void? registry_ok(Registry* registry) @private
{
    if (!registry || !registry.anchor || registry.closed) return REGISTRY_CLOSED~;
    if (registry.anchor != registry) return REGISTRY_MOVED~;
    if (registry.thread != platform::thread_id()) return WRONG_THREAD~;
}
fn BlobResource*? blob_resource(Blob blob) @private
{
    if (!blob.registry) return ownership::STALE_HANDLE~;
    registry_ok(blob.registry)!;
    if (blob.token.registry != &blob.registry.leases) return ownership::STALE_HANDLE~;
    return lease::access{BlobResource}(blob.token);
}
fn void? Registry.init(&self)
{ if (self.anchor) return ALREADY_INITIALIZED~; self.anchor=self; self.thread=platform::thread_id(); }
fn void? Registry.close(&self)
{ registry_ok(self)!; self.leases.close()!; self.closed=true; }
fn Blob? bytes(Registry* registry,char[] data)
{
    registry_ok(registry)!;
    if (data.len>MAX_BYTES) return INVALID_BLOB~;
    if (next_blob_identity == ulong::max) return SERIAL_EXHAUSTED~;
    BlobResource value={.bytes=mem::new_array(char,data.len),.identity=next_blob_identity,.thread=registry.thread};
    defer catch value.dispose();
    foreach (i,byte : data) value.bytes[i]=byte;
    BlobOwner owner=registry.leases.new(value)!;
    next_blob_identity++; return {registry,owner};
}
fn Blob? Blob.clone(self) { (void)blob_resource(self)!; return {self.registry,self.token.clone()!}; }
fn Blob Blob.take(&self) { Blob value=*self; *self={}; return value; }
fn void? Blob.release(&self) { (void)blob_resource(*self)!; self.token.release()!; *self={}; }
fn void Blob.dispose(&self) { if (self.registry) self.release()!!; }
fn WeakBlob? Blob.downgrade(self) { (void)blob_resource(self)!; return {self.registry,self.token.downgrade()!}; }
fn Blob? WeakBlob.upgrade(self)
{
    if (!self.registry) return ownership::STALE_HANDLE~;
    registry_ok(self.registry)!;
    if (self.token.registry != &self.registry.leases) return ownership::STALE_HANDLE~;
    return {self.registry,self.token.upgrade()!};
}
fn usz? Blob.size(self) => (usz)blob_resource(self)!.bytes.len;
fn ulong? Blob.identity(self) => blob_resource(self)!.identity;
fn usz? Blob.copy_bytes(self,char[] output)
{
    BlobResource* value=blob_resource(self)!;
    if (output.len<value.bytes.len) return CAPACITY~;
    foreach (i,byte : value.bytes) output[i]=byte;
    return (usz)value.bytes.len;
}
