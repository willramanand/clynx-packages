module any_weak_view_resource_copy;
import gpui, gpui::entity, ui::views;
fn void reject_copy(gpui::App* app, entity::Entity{views::AnyWeakView} owner)
{
    views::AnyWeakView copied=owner.read(app)!!;
}
