module invalid_app_action_set;
import gpui::app_action_capture;
struct Resource {uint id;}
fn void Resource.dispose(&self) {}
fn int main()
{
    app_action_capture::View{Resource} capture;Resource value;
    capture.set(value)!!;
    return 0;
}
