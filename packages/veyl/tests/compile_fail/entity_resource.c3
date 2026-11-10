// Must fail at the copying constructor; declared resources require adoption.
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
