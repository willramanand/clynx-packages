module list_registry_copy;
import gpui,gpui::entity,ui::list;
fn void reject(gpui::App* app,entity::Entity{list::Registry} owner)
{list::Registry copied=owner.read(app)!!;}
