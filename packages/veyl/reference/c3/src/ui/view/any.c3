// Checked C3 type erasure of pinned GPUI AnyView/AnyWeakView behavior.
// Reference view.rs blob 733373aac182f14cbd4d3c119a59d2386f173e4d.
module ui::views;
import gpui @public, ownership, ownership::lease @public;
import ui::elements @public;
alias el=module ui::elements;
excuse { REGISTRY_CLOSED, TYPE_MISMATCH, VIEW_BUSY }
alias DropFn @private = fn void(void* payload);
alias UpgradeFn @private = fn void*?(void* payload);
alias MountFn @private = fn el::Node?(void* payload, el::Frame frame, el::Node parent, el::Element description);
alias ValidateFn @private = fn gpui::EntityId?(void* payload, gpui::App* app);
alias RenderExistingFn @private = fn void?(void* payload, el::Frame frame, el::Node root);
struct Operations @private { DropFn strong_drop, weak_drop; UpgradeFn upgrade; MountFn mount; ValidateFn validate; RenderExistingFn render_existing; }
struct StrongResource @private { Data* data; }
struct WeakResource @private { Data* data; }
alias StrongLeases=lease::Registry{StrongResource};
alias StrongOwner=lease::Owner{StrongResource};
alias StrongToken=lease::Weak{StrongResource};
alias WeakLeases=lease::Registry{WeakResource};
alias WeakOwner=lease::Owner{WeakResource};
alias WeakToken=lease::Weak{WeakResource};
struct Registry
{
    Registry* anchor;
    gpui::App* app;
    ulong app_identity;
    StrongLeases strong;
    WeakLeases weak;
    bool closed;
}
struct AnyView { Registry* registry; StrongOwner token; }
// Owns a weak metadata lease, never a strong model/entity lease.
struct AnyWeakView { Registry* registry; WeakOwner token; }
struct Info { typeid value_type; gpui::EntityId entity; bool rendering; }
struct Data @private
{
    void* strong_payload;
    void* weak_payload;
    Operations operations;
    Info info;
    StrongToken strong_token;
    WeakToken weak_token;
    uint references; // one per live strong/weak control object, not per lease
}
fn void drop_reference(Data* data) @private
{
    if (--data.references) return;
    data.operations.weak_drop(data.weak_payload);
    mem::free(data);
}
fn void StrongResource.dispose(&self)
{
    Data* data=self.data;
    void* payload=data.strong_payload;
    data.strong_payload=null; data.strong_token={};
    data.operations.strong_drop(payload);
    drop_reference(data); *self={};
}
fn void WeakResource.dispose(&self)
{
    Data* data=self.data; data.weak_token={};
    drop_reference(data); *self={};
}
fn void? registry_ok(Registry* registry) @private
{
    if (!registry || !registry.anchor || registry.closed) return REGISTRY_CLOSED~;
    if (registry.anchor != registry) return ownership::REGISTRY_MOVED~;
    gpui::validate_app(registry.app)!;
    if (registry.app.identity != registry.app_identity) return gpui::WRONG_APP~;
}
fn Data*? access(AnyView value) @private
{
    if (!value.registry) return ownership::STALE_HANDLE~;
    registry_ok(value.registry)!;
    if (value.token.registry != &value.registry.strong) return ownership::STALE_HANDLE~;
    return lease::access{StrongResource}(value.token)!.data;
}
fn Data*? access_weak(AnyWeakView value) @private
{
    if (!value.registry) return ownership::STALE_HANDLE~;
    registry_ok(value.registry)!;
    if (value.token.registry != &value.registry.weak) return ownership::STALE_HANDLE~;
    return lease::access{WeakResource}(value.token)!.data;
}
fn void? Registry.init(&self, gpui::App* app)
{
    if (self.anchor) return gpui::ALREADY_INITIALIZED~;
    gpui::attach_resource(app)!;
    self.anchor=self; self.app=app; self.app_identity=app.identity;
}
fn void? Registry.close(&self)
{
    registry_ok(self)!; self.strong.close()!; self.weak.close()!;
    self.closed=true; gpui::detach_resource(self.app);
}
fn AnyView? register_strong(Registry* registry, Info info, void* strong_payload, void* weak_payload, Operations operations) @private
{
    registry_ok(registry)!;
    Data* data=mem::new(Data); defer catch mem::free(data);
    *data={.strong_payload=strong_payload,.weak_payload=weak_payload,.operations=operations,.info=info,.references=1};
    StrongOwner token=registry.strong.new((StrongResource){data})!;
    data.strong_token=token.downgrade()!!;
    return {registry,token};
}
fn AnyWeakView? register_weak(Registry* registry, Info info, void* weak_payload, Operations operations) @private
{
    registry_ok(registry)!;
    Data* data=mem::new(Data); defer catch mem::free(data);
    *data={.weak_payload=weak_payload,.operations=operations,.info=info,.references=1};
    WeakOwner token=registry.weak.new((WeakResource){data})!;
    data.weak_token=token.downgrade()!!;
    return {registry,token};
}
fn Info? AnyView.info(self) => access(self)!.info;
fn typeid? AnyView.entity_type(self) => access(self)!.info.value_type;
fn gpui::EntityId? AnyView.id(self) => access(self)!.info.entity;
fn bool? AnyView.same_entity(self, AnyView other)
{
    Data* a=access(self)!; Data* b=access(other)!;
    return self.registry.app == other.registry.app && a.info.entity.equals(b.info.entity);
}
fn AnyView? AnyView.clone(self) { (void)access(self)!; return {self.registry,self.token.clone()!}; }
fn AnyView AnyView.take(&self) { AnyView result=*self; *self={}; return result; }
fn void? AnyView.release(&self) { (void)access(*self)!; self.token.release()!; *self={}; }
fn void AnyView.dispose(&self) { if (self.registry) self.release()!!; }
fn AnyWeakView? AnyView.downgrade(self)
{
    Data* data=access(self)!;
    WeakOwner? existing=data.weak_token.upgrade();
    if (catch err=existing) { if (err != ownership::STALE_HANDLE) return err~; }
    else { return {self.registry,existing}; }
    WeakOwner token=self.registry.weak.new((WeakResource){data})!;
    data.references++; data.weak_token=token.downgrade()!!;
    return {self.registry,token};
}
fn Info? AnyWeakView.info(self) => access_weak(self)!.info;
fn typeid? AnyWeakView.entity_type(self) => access_weak(self)!.info.value_type;
fn gpui::EntityId? AnyWeakView.id(self) => access_weak(self)!.info.entity;
fn AnyWeakView? AnyWeakView.clone(self) { (void)access_weak(self)!; return {self.registry,self.token.clone()!}; }
fn AnyWeakView AnyWeakView.take(&self) { AnyWeakView result=*self; *self={}; return result; }
fn void? AnyWeakView.release(&self) { (void)access_weak(*self)!; self.token.release()!; *self={}; }
fn void AnyWeakView.dispose(&self) { if (self.registry) self.release()!!; }
fn AnyView? AnyWeakView.upgrade(self)
{
    Data* data=access_weak(self)!;
    // Keep metadata alive even if model disposal reenters weak-handle cleanup.
    AnyWeakView pin=self.clone()!; defer pin.release()!!;
    if (data.strong_payload) return {self.registry,data.strong_token.upgrade()!};
    void* payload=data.operations.upgrade(data.weak_payload)!;
    defer catch data.operations.strong_drop(payload);
    StrongOwner token=self.registry.strong.new((StrongResource){data})!;
    data.references++; data.strong_payload=payload; data.strong_token=token.downgrade()!!;
    return {self.registry,token};
}
fn el::Node? AnyView.mount(self, el::Frame frame, el::Node parent, el::Element description)
{
    (void)el::require_phase(frame,el::Phase.BUILD)!;
    Data* data=access(self)!;
    if (self.registry.app != frame.tree.app) return gpui::WRONG_APP~;
    if (data.info.rendering) return VIEW_BUSY~;
    AnyView pin=self.clone()!; defer pin.release()!!;
    data.info.rendering=true; defer data.info.rendering=false;
    return data.operations.mount(data.strong_payload,frame,parent,description);
}

fn gpui::EntityId? AnyView.validate(self)
{ Data* data=access(self)!; return data.operations.validate(data.strong_payload,self.registry.app); }
fn void? render_into_existing(AnyView self,el::Frame frame,el::Node root) @private
{
    Data* data=access(self)!;
    if (self.registry.app!=frame.tree.app) return gpui::WRONG_APP~;
    if (data.info.rendering) return VIEW_BUSY~;
    AnyView pin=self.clone()!;defer pin.dispose();data.info.rendering=true;defer data.info.rendering=false;
    data.operations.render_existing(data.strong_payload,frame,root)!;
}
