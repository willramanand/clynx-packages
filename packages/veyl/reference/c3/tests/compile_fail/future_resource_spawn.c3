module invalid_future_spawn;
import gpui, gpui::future;
struct Resource { uint id; }
fn void Resource.dispose(&self) {}
fn gpui::TaskPoll? poll(future::Context{Resource, uint} context) { (void)context; return gpui::TaskPoll.READY; }
fn int main()
{
    gpui::App app;
    (void)future::spawn{Resource, uint}(&app, {1}, &poll)!!;
    return 0;
}
