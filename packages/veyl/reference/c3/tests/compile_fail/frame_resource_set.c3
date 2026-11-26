module invalid_frame_set;
import gpui, gpui::frame;
struct Resource { uint id; }
fn void Resource.dispose(&self) {}
fn int main()
{
    frame::View{Resource} capture;
    capture.set({1})!!;
    return 0;
}
