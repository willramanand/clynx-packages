module any_view_resource_copy;
import gpui, gpui::entity, ui::views;
fn void reject_copy(gpui::App* app, entity::Entity{views::AnyView} owner)
{
    views::AnyView copied=owner.read(app)!!;
}
