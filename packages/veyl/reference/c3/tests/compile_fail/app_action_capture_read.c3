module invalid_app_action_read;
import gpui::app_action_capture;
struct Resource {uint id;}
fn void Resource.dispose(&self) {}
fn int main()
{
    app_action_capture::View{Resource} capture;
    Resource copied=capture.read()!!;
    return (int)copied.id;
}
