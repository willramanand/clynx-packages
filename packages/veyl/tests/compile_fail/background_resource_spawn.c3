module invalid_background_spawn;
import gpui, gpui::background;
struct Resource { uint id; }
fn void Resource.dispose(&self) {}
fn void? work(background::Context{Resource,uint} context) { context.complete(1)!; }
fn int main()
{
    gpui::App app; app.init()!!;
    (void)background::spawn{Resource,uint}(&app, {1}, &work)!!;
    return 0;
}
