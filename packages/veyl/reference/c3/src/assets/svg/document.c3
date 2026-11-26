// Explicit main-thread parsed vector ownership. Assignment aliases a lease.
module svg;
import svg::backend @public, ownership, ownership::lease @public, platform, image @public, libc;
excuse { INVALID_SVG, UNSUPPORTED_SVG, CAPACITY, RASTER_FAILED, ABI_MISMATCH, REGISTRY_CLOSED, REGISTRY_MOVED, WRONG_THREAD, ALREADY_INITIALIZED }
const MAX_BYTES=1048576;
enum Mode : uint { COLOR, ALPHA }
struct Size { float width,height; uint nodes; }
struct Resource @private { backend::Vector vector; Size size; uint thread; }
fn void Resource.dispose(&self)
{
    if (self.thread != platform::thread_id()) libc::abort();
    self.vector.close();
    *self={};
}
alias Leases=lease::Registry{Resource};
alias Owner=lease::Owner{Resource};
alias Token=lease::Weak{Resource};
struct Registry { Registry* anchor; Leases leases; uint thread; bool closed; }
struct Document { Registry* registry; Owner token; }
struct WeakDocument { Registry* registry; Token token; }
fn void? registry_ok(Registry* registry) @private
{
    if (!registry || !registry.anchor || registry.closed) return REGISTRY_CLOSED~;
    if (registry.anchor != registry) return REGISTRY_MOVED~;
    if (registry.thread != platform::thread_id()) return WRONG_THREAD~;
}
fn Resource*? resource(Document document) @private
{
    if (!document.registry) return ownership::STALE_HANDLE~;
    registry_ok(document.registry)!;
    if (document.token.registry != &document.registry.leases) return ownership::STALE_HANDLE~;
    return lease::access{Resource}(document.token);
}
fn void? Registry.init(&self)
{ if (self.anchor) return ALREADY_INITIALIZED~; self.anchor=self; self.thread=platform::thread_id(); }
fn void? Registry.close(&self)
{ registry_ok(self)!; self.leases.close()!; self.closed=true; }
fn Document? parse(Registry* registry,String bytes)
{
    registry_ok(registry)!;
    if (!bytes.len || bytes.len>MAX_BYTES) return INVALID_SVG~;
    Resource candidate={.thread=registry.thread};
    defer catch candidate.dispose();
    candidate.vector.open(bytes)!;
    candidate.size={candidate.vector.width,candidate.vector.height,candidate.vector.nodes};
    return {registry,registry.leases.new(candidate)!};
}
fn Document? Document.clone(self) { (void)resource(self)!; return {self.registry,self.token.clone()!}; }
fn Document Document.take(&self) { Document result=*self; *self={}; return result; }
fn void? Document.release(&self) { (void)resource(*self)!; self.token.release()!; *self={}; }
fn void Document.dispose(&self) { if (self.registry) self.release()!!; }
fn WeakDocument? Document.downgrade(self) { (void)resource(self)!; return {self.registry,self.token.downgrade()!}; }
fn Document? WeakDocument.upgrade(self)
{
    if (!self.registry) return ownership::STALE_HANDLE~;
    registry_ok(self.registry)!;
    if (self.token.registry != &self.registry.leases) return ownership::STALE_HANDLE~;
    return {self.registry,self.token.upgrade()!};
}
fn Size? Document.size(self) => resource(self)!.size;
fn image::Owner? Document.rasterize(self,image::Registry* images,image::Size size,Mode mode=Mode.COLOR)
{
    Resource* source=resource(self)!;
    image::registry_ok(images)!;
    if (!size.width || !size.height || size.width>image::MAX_DIMENSION || size.height>image::MAX_DIMENSION || mode<Mode.COLOR || mode>Mode.ALPHA) return INVALID_SVG~;
    char[] pixels=source.vector.raster(size.width,size.height,(uint)mode)!; defer mem::free(pixels);
    return image::rgba(images,size.width,size.height,pixels);
}
