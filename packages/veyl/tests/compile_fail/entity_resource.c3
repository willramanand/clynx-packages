// Must fail at the entity API: scoped value state cannot copy an owning resource.
module entity_resource_invalid;
import gpui, gpui::entity;
struct Resource { int value; }
fn void Resource.dispose(&self) {}
fn void invalid()
{
    gpui::App app;
    app.init()!!;
    entity::Store{Resource} store;
    store.init(&app)!!;
    entity::Entity{Resource} resource = store.new({})!!;
}
