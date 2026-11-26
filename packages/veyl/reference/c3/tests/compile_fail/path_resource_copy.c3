module path_resource_copy;
import gpui, gpui::entity, ui::path;
fn void reject_copy(gpui::App* app,entity::Entity{path::Path} owner)
{
    path::Path copied=owner.read(app)!!;
}
