module invalid_event_read;
import gpui::event_values;
struct Resource { uint id; }
fn void Resource.dispose(&self) {}
fn int main()
{
    event_values::View{Resource} view;
    Resource copied = view.read()!!;
    return (int)copied.id;
}
