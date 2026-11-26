module cached_view_copy;
import gpui, gpui::entity, ui::views;
fn void reject_copy(gpui::App* app,entity::Entity{views::CachedView} owner)
{
    views::CachedView copied=owner.read(app)!!;
}
