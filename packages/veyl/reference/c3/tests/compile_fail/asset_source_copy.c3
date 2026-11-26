module asset_source_copy;
import gpui, gpui::entity, assets;
fn void reject_copy(gpui::App* app,entity::Entity{assets::Source} owner)
{
    assets::Source copied=owner.read(app)!!;
}
