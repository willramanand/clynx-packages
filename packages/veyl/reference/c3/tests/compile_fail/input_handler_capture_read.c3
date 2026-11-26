module invalid_input_capture_read;
import ui::input_handler::capture;
struct Resource { uint id; }
fn void Resource.dispose(&self) { *self={}; }
fn int main()
{
    capture::View{uint,Resource} view;
    Resource copied=view.read()!!;
    return (int)copied.id;
}
