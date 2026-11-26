module svg_resource_copy;
import gpui, gpui::entity, svg;
fn void reject_copy(gpui::App* app,entity::Entity{svg::Document} owner)
{
    svg::Document copied=owner.read(app)!!;
}
