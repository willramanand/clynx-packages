module element_semantic_registry_copy;
import gpui,gpui::entity,ui::accessibility;
fn void reject(gpui::App* app,entity::Entity{accessibility::Registry} owner)
{accessibility::Registry copied=owner.read(app)!!;}
