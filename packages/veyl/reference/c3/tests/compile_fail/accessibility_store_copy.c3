module accessibility_store_copy;
import gpui, gpui::entity, accessibility;
fn void reject_copy(gpui::App* app,entity::Entity{accessibility::Store} owner)
{
    accessibility::Store copied=owner.read(app)!!;
}
