module font_set_resource_copy;
import gpui, gpui::entity, text;
fn void reject_copy(gpui::App* app,entity::Entity{text::FontSet} owner)
{
    text::FontSet copied=owner.read(app)!!;
}
