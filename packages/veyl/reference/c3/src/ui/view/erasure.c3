// Generic bridge for the private AnyView strong/weak payloads. No public void* API.
module ui::view <Type>;
import ui::views @public;
import ui::elements;
import gpui;
import gpui::entity;
alias erased=module ui::views;
alias el=module ui::elements;
fn void erased_strong_drop(void* payload) @private
{
    View* value=payload; value.release()!!; mem::free(value);
}
fn void erased_weak_drop(void* payload) @private { mem::free(payload); }
fn void*? erased_upgrade(void* payload) @private
{
    WeakView* weak=payload;
    View value=weak.upgrade()!;
    View* result=mem::new(View); *result=value; return result;
}
fn el::Node? erased_mount(void* payload, el::Frame frame, el::Node parent, el::Element description) @private
{
    View* value=payload; return value.mount(frame,parent,description);
}
fn gpui::EntityId? erased_validate(void* payload,gpui::App* app) @private
{ View* value=payload;return value.id(app); }
fn void? erased_render_existing(void* payload,el::Frame frame,el::Node root) @private
{ View* value=payload;render_existing(*value,frame,root)!; }
fn erased::Operations operations() @private => {&erased_strong_drop,&erased_weak_drop,&erased_upgrade,&erased_mount,&erased_validate,&erased_render_existing};
fn erased::AnyView? erase(erased::Registry* registry, View* source)
{
    erased::registry_ok(registry)!;
    if (!source) return el::INVALID_VIEW~;
    gpui::EntityId id=source.id(registry.app)!;
    WeakView weak=source.downgrade()!;
    View* strong_payload=mem::new(View); defer catch mem::free(strong_payload);
    WeakView* weak_payload=mem::new(WeakView); defer catch mem::free(weak_payload);
    *strong_payload=*source; *weak_payload=weak;
    erased::AnyView result=erased::register_strong(registry,{Type,id,false},strong_payload,weak_payload,operations())!;
    *source={}; return result;
}
fn erased::AnyView? erase_clone(erased::Registry* registry, View source)
{
    erased::registry_ok(registry)!;
    (void)source.id(registry.app)!;
    View value=source.clone()!; defer catch value.release()!!;
    return erase(registry,&value);
}
fn erased::AnyWeakView? erase_weak(erased::Registry* registry, WeakView source)
{
    erased::registry_ok(registry)!;
    gpui::EntityId id=source.id(registry.app)!;
    WeakView* weak_payload=mem::new(WeakView); defer catch mem::free(weak_payload);
    *weak_payload=source;
    return erased::register_weak(registry,{Type,id,false},weak_payload,operations());
}
fn View? clone_typed(erased::AnyView source)
{
    erased::Data* data=erased::access(source)!;
    if (data.info.value_type != Type) return erased::TYPE_MISMATCH~;
    View* value=data.strong_payload;
    return value.clone();
}
fn View? downcast(erased::AnyView* source)
{
    if (!source) return el::INVALID_VIEW~;
    View result=clone_typed(*source)!; defer catch result.release()!!;
    source.release()!;
    return result;
}
fn gpui::entity::Entity{Type}? downcast_entity(erased::AnyView* source)
{
    View result=downcast(source)!;
    return result.entity.take();
}
