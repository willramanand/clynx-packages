module text_line_resource_copy;
import gpui, gpui::entity, text;
fn void reject_copy(gpui::App* app,entity::Entity{text::TextLine} owner)
{
    text::TextLine copied=owner.read(app)!!;
}
