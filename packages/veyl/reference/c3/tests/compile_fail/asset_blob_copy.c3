module asset_blob_copy;
import gpui, gpui::entity, assets;
fn void reject_copy(gpui::App* app,entity::Entity{assets::Blob} owner)
{
    assets::Blob copied=owner.read(app)!!;
}
