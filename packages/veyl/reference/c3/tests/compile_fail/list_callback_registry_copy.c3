module list_callback_registry_copy;
import gpui,gpui::entity,ui::list::callbacks;
fn void reject(gpui::App* app,entity::Entity{callbacks::Registry} owner)
{callbacks::Registry copied=owner.read(app)!!;}
