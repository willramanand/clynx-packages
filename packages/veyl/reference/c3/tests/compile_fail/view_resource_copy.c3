module view_resource_copy;
import gpui, gpui::entity, ui::view;
struct Model { uint value; }
fn void reject_copy(gpui::App* app, entity::Entity{view::View{Model}} container)
{
    view::View{Model} copied=container.read(app)!!;
}
