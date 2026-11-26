module invalid_frame_schedule;
import gpui, gpui::frame;
struct Resource { uint id; }
fn void Resource.dispose(&self) {}
fn void? callback(frame::View{Resource} capture,gpui::App* app,gpui::FrameTick tick) {}
fn int main()
{
    gpui::FrameScheduler scheduler;
    (void)frame::schedule{Resource}(scheduler,{1},&callback)!!;
    return 0;
}
