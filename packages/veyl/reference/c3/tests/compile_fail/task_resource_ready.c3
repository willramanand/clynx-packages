module invalid_task_ready;
import gpui, gpui::tasks;
struct Resource { uint id; }
fn void Resource.dispose(&self) {}
fn int main()
{
    gpui::App app;
    (void)tasks::ready{Resource}(&app, {1})!!;
    return 0;
}
