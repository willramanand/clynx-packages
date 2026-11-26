// Private checked bridge from App routing identities to retained C3 windows.
module ui::windows;
import gpui @public, ui::views @public;
fn gpui::WindowRoute window_route(AnyWindowHandle handle) @private
{ return {handle.registry,handle.registry.app_identity,handle.id.registry,handle.id.generation,handle.id.slot}; }
fn AnyWindowHandle current_window_target(gpui::App* app,gpui::WindowRoute route) @private
{
    if (!route.owner || route.app!=app.identity) return {};
    Registry* registry=route.owner;
    if (registry.app!=app || registry.identity!=route.registry || registry.app_identity!=app.identity) return {};
    if (catch registry_ok(registry)) return {};
    if (!route.slot || route.slot>registry.slots.len) return {};
    Slot* slot=&registry.slots[route.slot-1];
    if (!slot.record || slot.generation!=route.generation) return {};
    Record* record=slot.record;
    if (record.access!=Access.NONE || (record.desktop_busy&&!modal_updates_allowed(record)) || registry.mutating) return {};
    if (try root_type=record.root.entity_type()) return {registry,{route.registry,route.generation,route.slot},root_type};
    return {};
}
