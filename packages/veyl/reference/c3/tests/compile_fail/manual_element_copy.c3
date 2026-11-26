module manual_element_copy;
import gpui, gpui::entity, ui::dynamic;
fn void reject_copy(gpui::App* app,entity::Entity{dynamic::ManualElement} owner)
{
    dynamic::ManualElement copied=owner.read(app)!!;
}
