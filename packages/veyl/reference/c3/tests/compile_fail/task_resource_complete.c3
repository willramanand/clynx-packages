module invalid_task_complete;
import gpui::future;
struct Resource { uint id; }
fn void Resource.dispose(&self) {}
fn int main()
{
    future::Context{uint, Resource} context;
    context.complete({1})!!;
    return 0;
}
