// Typed entity-backed eager View adaptation, explicit C3 entity leases.
// Pinned GPUI view.rs: 733373aac182f14cbd4d3c119a59d2386f173e4d.
module ui::view <Type>;
import gpui, gpui::entity @public, ownership;
import ui::elements @public;
alias el=module ui::elements;
alias entity=module gpui::entity;
alias RenderFn = fn void?(entity::Context{Type} model, el::ComposeContext context);
struct View { entity::Entity{Type} entity; RenderFn render; }
struct WeakView { entity::WeakEntity{Type} entity; RenderFn render; }
fn View? adopt(gpui::App* app, entity::Entity{Type}* source, RenderFn render)
{
    if (!source || !render) return el::INVALID_VIEW~;
    (void)source.id(app)!;
    return {source.take(),render};
}
fn View? clone_entity(gpui::App* app, entity::Entity{Type} source, RenderFn render)
{
    if (!render) return el::INVALID_VIEW~;
    (void)source.id(app)!;
    return {source.clone()!,render};
}
fn View? View.clone(self)
{
    if (!self.render) return el::INVALID_VIEW~;
    return {self.entity.clone()!,self.render};
}
fn View View.take(&self) { View result=*self; *self={}; return result; }
fn void? View.release(&self) { self.entity.release()!; *self={}; }
fn void View.dispose(&self) { if (self.entity.store) self.release()!!; }
fn gpui::EntityId? View.id(self, gpui::App* app)
{
    if (!self.render) return el::INVALID_VIEW~;
    return self.entity.id(app);
}
fn WeakView? View.downgrade(self)
{
    if (!self.render) return el::INVALID_VIEW~;
    return {self.entity.downgrade()!,self.render};
}
fn View? WeakView.upgrade(self)
{
    if (!self.render) return el::INVALID_VIEW~;
    return {self.entity.upgrade()!,self.render};
}
fn gpui::EntityId? WeakView.id(self, gpui::App* app)
{
    if (!self.render) return el::INVALID_VIEW~;
    entity::validate_store{Type}(self.entity.store)!;
    if (self.entity.store.app != app) return gpui::WRONG_APP~;
    if (self.entity.pin.registry != &self.entity.store.storage) return gpui::WRONG_APP~;
    if (self.entity.pin.registry.anchor != &self.entity.store.storage ||
        self.entity.pin.registry.identity != self.entity.pin.registry_identity || !self.entity.pin.slot ||
        self.entity.pin.slot > self.entity.pin.registry.slots.len || !self.entity.pin.generation) return ownership::STALE_HANDLE~;
    return {(uptr)self.entity.store,Type,self.entity.pin.registry_identity,self.entity.pin.generation,self.entity.pin.slot};
}
fn el::Node? View.mount(self, el::Frame frame, el::Node parent, el::Element description)
{
    el::State* state=el::require_phase(frame,el::Phase.BUILD)!;
    if (!self.render) return el::INVALID_VIEW~;
    gpui::EntityId id=self.entity.id(frame.tree.app)!;
    el::Node root;
    self.entity.@update(frame.tree.app; entity::Context{Type} model)
    {
        el::ComposeContext context=el::begin_composition(frame,parent,description,el::NamespaceKind.VIEW,Type,id)!;
        defer el::end_composition(context)!!;
        root=context.root()!;
        if (catch err=self.render(model,context)) { el::poison_composition(frame); return err~; }
        if (state.compose_failed || state.custom_failed) return el::COMPOSITION_FAILED~;
    }!;
    return root;
}

fn void? render_existing(View self,el::Frame frame,el::Node root) @private
{
    el::State* state=el::require_phase(frame,el::Phase.BUILD)!;
    (void)self.id(frame.tree.app)!;
    self.entity.@update(frame.tree.app;entity::Context{Type} model)
    {
        el::ComposeContext context=el::begin_existing_composition(frame,root)!;
        defer el::end_composition(context)!!;
        if(catch err=self.render(model,context)){el::poison_composition(frame);return err~;}
        if(state.compose_failed || state.custom_failed)return el::COMPOSITION_FAILED~;
    }!;
}
