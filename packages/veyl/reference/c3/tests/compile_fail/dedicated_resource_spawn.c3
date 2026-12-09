module invalid_dedicated_spawn;
import gpui, gpui::background;
struct Resource { uint id; }
fn void Resource.dispose(&self) {}
fn void? work(background::Context{Resource,uint} context) { context.complete(1)!; }
fn int main()
{
    gpui::App app; app.init()!!; gpui::Dedicated session = gpui::open_dedicated(&app)!!;
    (void)background::spawn_on{Resource,uint}(session, {.id=1}, &work)!!;
    return 0;
}
