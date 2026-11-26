module invalid_window_action_read;
import ui::window::action_capture;
struct Resource {uint id;}
fn void Resource.dispose(&self) {}
fn int main()
{
    action_capture::View{Resource} capture;
    Resource copied=capture.read()!!;
    return (int)copied.id;
}
