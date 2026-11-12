module ui::path;
import ownership, ownership::lease @public, platform;
struct Resource @private { Triangle[] triangles; Bounds bounds; AAStorage aa; }
fn void Resource.dispose(&self) { self.aa.dispose(); mem::free(self.triangles); *self={}; }
alias Leases=lease::Registry{Resource};
alias Owner=lease::Owner{Resource};
alias Token=lease::Weak{Resource};
struct Registry { Registry* anchor; Leases leases; uint thread; bool closed; }
struct Path { Registry* registry; Owner token; }
struct WeakPath { Registry* registry; Token token; }
fn void? registry_ok(Registry* registry) @private
{
    if (!registry || !registry.anchor || registry.closed) return REGISTRY_CLOSED~;
    if (registry.anchor != registry) return REGISTRY_MOVED~;
    if (registry.thread != platform::thread_id()) return WRONG_THREAD~;
}
fn Resource*? resource(Path path) @private
{
    if (!path.registry) return ownership::STALE_HANDLE~;
    registry_ok(path.registry)!;
    if (path.token.registry != &path.registry.leases) return ownership::STALE_HANDLE~;
    return lease::access{Resource}(path.token);
}
fn void? Registry.init(&self)
{ if (self.anchor) return ALREADY_INITIALIZED~; self.anchor=self; self.thread=platform::thread_id(); }
fn void? Registry.close(&self)
{ registry_ok(self)!; self.leases.close()!; self.closed=true; }
fn Path? Path.clone(self) { (void)resource(self)!; return {self.registry,self.token.clone()!}; }
fn Path Path.take(&self) { Path value=*self; *self={}; return value; }
fn void? Path.release(&self) { (void)resource(*self)!; self.token.release()!; *self={}; }
fn void Path.dispose(&self) { if (self.registry) self.release()!!; }
fn Bounds? Path.bounds(self) => resource(self)!.bounds;
fn sz? Path.triangle_count(self) => resource(self)!.triangles.len;
fn sz? Path.copy_triangles(self,Triangle[] destination)
{
    Resource* value=resource(self)!;
    if (destination.len < value.triangles.len) return CAPACITY~;
    foreach (i,triangle : value.triangles) destination[i]=triangle;
    return value.triangles.len;
}
fn WeakPath? Path.downgrade(self) { (void)resource(self)!; return {self.registry,self.token.downgrade()!}; }
fn Path? WeakPath.upgrade(self)
{
    if (!self.registry) return ownership::STALE_HANDLE~;
    registry_ok(self.registry)!;
    if (self.token.registry != &self.registry.leases) return ownership::STALE_HANDLE~;
    return {self.registry,self.token.upgrade()!};
}
