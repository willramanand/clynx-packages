module focus_handle_resource_copy;
import gpui, gpui::entity;
fn void reject_copy(gpui::App* app,entity::Entity{gpui::FocusHandle} owner)
{
    gpui::FocusHandle copied=owner.read(app)!!;
}
