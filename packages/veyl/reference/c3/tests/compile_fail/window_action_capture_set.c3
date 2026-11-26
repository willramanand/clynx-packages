module invalid_window_action_set;
import ui::window::action_capture;
struct Resource {uint id;}
fn void Resource.dispose(&self) {}
fn int main()
{
    action_capture::View{Resource} capture;
    capture.set((Resource){})!!;
    return 0;
}
