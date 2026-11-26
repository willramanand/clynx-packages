module cache_registry_copy;
import gpui, gpui::entity, ui::views;
fn void reject_copy(gpui::App* app,entity::Entity{views::CacheRegistry} owner)
{
    views::CacheRegistry copied=owner.read(app)!!;
}
