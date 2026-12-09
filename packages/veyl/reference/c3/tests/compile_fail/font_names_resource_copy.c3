module font_names_resource_copy;
import gpui, gpui::entity, text;
fn void reject_copy(gpui::App* app,entity::Entity{text::FontNames} owner)
{
    text::FontNames copied=owner.read(app)!!;
}
