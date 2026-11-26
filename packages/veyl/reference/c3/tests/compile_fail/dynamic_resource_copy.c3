module dynamic_resource_copy;
import gpui, gpui::entity, ui::dynamic;
fn void reject_copy(gpui::App* app, entity::Entity{dynamic::AnyElement} owner)
{
    dynamic::AnyElement copied=owner.read(app)!!;
}
