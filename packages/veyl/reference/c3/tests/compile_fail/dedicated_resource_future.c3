module invalid_dedicated_future;
import gpui, gpui::background;
struct Resource { uint id; }
fn void Resource.dispose(&self) {}
fn gpui::TaskPoll? work(background::Context{Resource,uint} context) { context.complete(1)!; return gpui::TaskPoll.READY; }
fn int main()
{
    gpui::App app; app.init()!!; gpui::Dedicated session = gpui::open_dedicated(&app)!!;
    (void)background::spawn_future_on{Resource,uint}(session, {.id=1}, &work)!!;
    return 0;
}
