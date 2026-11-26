module line_cache_resource_copy;
import gpui, gpui::entity, text;
fn void reject_copy(gpui::App* app,entity::Entity{text::LineCache} owner)
{
    text::LineCache copied=owner.read(app)!!;
}
