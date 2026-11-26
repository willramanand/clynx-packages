// App-thread lifetime and explicit C3 ownership for the variable-height index.
module ui::list;
import gpui @public, ownership, ownership::lease @public;
import ui::list::callbacks @public;

struct Resource @private { Data* data; bool captured,delivering;ui::list::callbacks::ScrollHandler scroll;ui::list::callbacks::ReadinessHandler readiness; }
fn void Resource.dispose(&self) { self.scroll.dispose();self.readiness.dispose();mem::free(self.data); *self={}; }
alias Leases=lease::Registry{Resource};
alias Owner=lease::Owner{Resource};
alias WeakToken=lease::Weak{Resource};
struct Registry { Registry* anchor; gpui::App* app; ulong app_identity; Leases leases; bool closed; }
struct State { Registry* registry; Owner token; }
struct Weak { Registry* registry; WeakToken token; }
ulong next_model_identity=1;
fn void? registry_ok(Registry* registry) @private
{
    if (!registry || !registry.anchor || registry.closed) return REGISTRY_CLOSED~;
    if (registry.anchor != registry) return ownership::REGISTRY_MOVED~;
    gpui::validate_app(registry.app)!;
    if (registry.app.identity != registry.app_identity) return gpui::WRONG_APP~;
}
fn Data*? access(State state) @private
{
    if (!state.registry) return ownership::STALE_HANDLE~;
    registry_ok(state.registry)!;
    if (state.token.registry != &state.registry.leases) return ownership::STALE_HANDLE~;
    return lease::access{Resource}(state.token)!.data;
}
fn void? Registry.init(&self, gpui::App* app)
{
    if (self.anchor) return gpui::ALREADY_INITIALIZED~;
    gpui::attach_resource(app)!;
    self.anchor=self; self.app=app; self.app_identity=app.identity;
}
fn void? Registry.close(&self)
{
    registry_ok(self)!; self.leases.close()!;
    self.closed=true; gpui::detach_resource(self.app);
}
fn void Registry.dispose(&self){if(self.anchor && !self.closed)self.close()!!;}
fn State? Registry.create(&self, uint count)
{
    registry_ok(self)!;
    if (count > ITEM_LIMIT) return CAPACITY~;
    if (next_model_identity == ulong::max) return GENERATION_EXHAUSTED~;
    Data* data=mem::new(Data); defer catch mem::free(data);
    data.count=count; data.revision=1; data.reset_revision=1; data.identity=next_model_identity;
    for (uint i=0;i<count;i++) { data.serial++; data.items[i].id={(ulong)data.serial}; }
    rebuild(data)!;
    Owner token=self.leases.new((Resource){.data=data})!;
    next_model_identity++;
    return {self,token};
}
fn State? State.clone(self) { (void)access(self)!; return {self.registry,self.token.clone()!}; }
fn State State.take(&self) { State value=*self; *self={}; return value; }
fn void? State.release(&self) { (void)access(*self)!; self.token.release()!; *self={}; }
fn void State.dispose(&self){if(self.registry)self.release()!!;}
fn Weak? State.downgrade(self) { (void)access(self)!; return {self.registry,self.token.downgrade()!}; }
fn State? Weak.upgrade(self)
{
    if (!self.registry) return ownership::STALE_HANDLE~;
    registry_ok(self.registry)!;
    if (self.token.registry != &self.registry.leases) return ownership::STALE_HANDLE~;
    return {self.registry,self.token.upgrade()!};
}
