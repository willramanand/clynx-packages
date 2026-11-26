module font_file_resource_copy;
import gpui, gpui::entity, text;
fn void reject_copy(gpui::App* app,entity::Entity{text::FontFile} owner)
{
    text::FontFile copied=owner.read(app)!!;
}
