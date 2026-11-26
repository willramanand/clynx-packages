module list_state_copy;
import gpui,gpui::entity,ui::list;
fn void reject(gpui::App* app,entity::Entity{list::State} owner)
{list::State copied=owner.read(app)!!;}
