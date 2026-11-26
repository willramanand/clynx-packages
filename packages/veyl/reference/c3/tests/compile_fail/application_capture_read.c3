module application_capture_read;
import platform::application::callback_values;
struct Resource { uint id; }
fn void Resource.dispose(&self) {}
fn int main()
{
    callback_values::View{Resource} view;
    Resource copied=view.read()!!;
    return (int)copied.id;
}
