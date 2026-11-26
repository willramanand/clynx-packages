module invalid_common_bg_future;
import gpui, gpui::app_context_background, gpui::background;
struct Resource { uint id; }
fn void Resource.dispose(&self) {}
fn gpui::TaskPoll? poll(background::Context{Resource,uint} context)
{ context.complete(1)!; return gpui::TaskPoll.READY; }
fn int main()
{
    gpui::App app; app.init()!!;
    (void)app_context_background::spawn_future{Resource,uint}(&app,{1},&poll)!!;
    return 0;
}
