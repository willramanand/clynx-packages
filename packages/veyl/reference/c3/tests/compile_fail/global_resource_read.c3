module invalid_global_read;
import gpui, gpui::globals;
struct Resource { uint id; }
fn void Resource.dispose(&self) {}
fn int main()
{
    gpui::App app;
    Resource copied = globals::get{Resource}(&app)!!;
    return (int)copied.id;
}
