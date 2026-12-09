module invalid_timer_schedule;
import gpui, gpui::deferred_app, gpui::deferred_values;
struct Resource { uint id; }
fn void Resource.dispose(&self) {}
fn void? callback(deferred_values::View{Resource} capture, gpui::App* app) { (void)capture; (void)app; }
fn int main()
{
    gpui::App app;
    (void)deferred_app::after{Resource}(&app, 1, {1}, &callback)!!;
    return 0;
}
