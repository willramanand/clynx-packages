module component_resource_copy;
import ui::component, ui::elements;
struct Resource { uint value; }
fn void Resource.dispose(&self) { *self={}; }
fn void reject_copy(ui::elements::Frame frame, ui::elements::Node parent)
{
    (void)ui::component::add{Resource}(frame,parent,ui::elements::box((ui::elements::Key)1,0),(Resource){},null);
}
