module window_observer_capture_read;
import gpui::window_observer_values;
struct Resource { uint id; }
fn void Resource.dispose(&self) { *self={}; }
fn void reject_copy(window_observer_values::View{Resource} view)
{
    Resource copied=view.read()!!;
}
