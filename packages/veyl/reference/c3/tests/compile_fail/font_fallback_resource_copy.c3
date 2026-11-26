module font_fallback_resource_copy;
import gpui, gpui::entity, text;
fn void reject_copy(gpui::App* app,entity::Entity{text::FontFallbacks} owner)
{
    text::FontFallbacks copied=owner.read(app)!!;
}
