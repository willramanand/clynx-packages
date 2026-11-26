module custom_resource_copy;
import ui::custom, ui::elements;
struct Resource { int value; }
fn void Resource.dispose(&self) { self={}; }
struct PhaseState { int value; }
fn void reject_copy(ui::elements::Frame frame, ui::elements::Node parent)
{
    (void)ui::custom::add{Resource,PhaseState,PhaseState}(frame,parent,ui::elements::box((ui::elements::Key)1,0),(Resource){},{});
}
