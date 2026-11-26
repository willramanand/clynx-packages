module svg_cache_copy;
import gpui, gpui::entity, svg;
fn void reject_copy(gpui::App* app,entity::Entity{svg::Cache} owner)
{
    svg::Cache copied=owner.read(app)!!;
}
