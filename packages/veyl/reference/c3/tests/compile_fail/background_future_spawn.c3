module invalid_background_future;
import gpui, gpui::background;
struct Resource { uint id; }
fn void Resource.dispose(&self) {}
fn gpui::TaskPoll? poll(background::Context{Resource,uint} context)
{
    context.complete(1)!; return gpui::TaskPoll.READY;
}
fn int main()
{
    gpui::App app; app.init()!!;
    (void)background::spawn_future{Resource,uint}(&app, {.id=1}, &poll)!!;
    return 0;
}
