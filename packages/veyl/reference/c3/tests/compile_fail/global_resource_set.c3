module invalid_global_set;
import gpui, gpui::globals;
struct Resource { uint id; }
fn void Resource.dispose(&self) {}
fn int main()
{
    gpui::App app;
    globals::set{Resource}(&app, {1})!!;
    return 0;
}
