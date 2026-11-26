module invalid_frame_read;
import gpui, gpui::frame;
struct Resource { uint id; }
fn void Resource.dispose(&self) {}
fn int main()
{
    frame::View{Resource} capture;
    Resource copied=capture.read()!!;
    return (int)copied.id;
}
