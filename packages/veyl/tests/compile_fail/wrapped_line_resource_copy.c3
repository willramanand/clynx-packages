module wrapped_line_resource_copy;
import gpui, gpui::entity, text;
fn void reject_copy(gpui::App* app,entity::Entity{text::WrappedLine} owner)
{
    text::WrappedLine copied=owner.read(app)!!;
}
