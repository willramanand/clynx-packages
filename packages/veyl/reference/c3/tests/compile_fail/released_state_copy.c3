module released_state_copy;
import gpui::released_values;
struct Resource { uint id; }
fn void Resource.dispose(&self) { *self={}; }
fn void reject_copy(released_values::View{Resource} view)
{
    Resource copied=view.read()!!;
}
