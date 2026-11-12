module element_listener_registry_copy;
import gpui,gpui::entity,input::listeners;
fn void reject_copy(gpui::App* app,entity::Entity{listeners::Registry} owner)
{listeners::Registry copied=owner.read(app)!!;}
