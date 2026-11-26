module canvas_resource_copy;
import ui::canvas, ui::elements;
struct Resource { uint value; }
fn void Resource.dispose(&self) { *self={}; }
fn void reject_copy(ui::elements::Frame frame,ui::elements::Node parent)
{
    (void)ui::canvas::add{Resource,uint}(frame,parent,ui::elements::box((ui::elements::Key)1,0),(Resource){},{});
}
