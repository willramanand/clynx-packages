module accessibility_capture_read;
import accessibility::action_values;
struct Resource { uint id; }
fn void Resource.dispose(&self) { *self={}; }
fn int main()
{
    action_values::View{Resource} view;
    Resource copied=view.read()!!;
    return (int)copied.id;
}
