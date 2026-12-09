module invalid_common_background_spawn;
import gpui, gpui::app_context_background, gpui::background;
struct Resource { uint id; }
fn void Resource.dispose(&self) {}
fn void? work(background::Context{Resource,uint} context) { context.complete(1)!; }
fn int main()
{
    gpui::App app; app.init()!!;
    (void)app_context_background::spawn{Resource,uint}(&app,{1},&work)!!;
    return 0;
}
