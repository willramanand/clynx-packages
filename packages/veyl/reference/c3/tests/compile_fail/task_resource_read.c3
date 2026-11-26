module invalid_task_read;
import gpui::tasks;
struct Resource { uint id; }
fn void Resource.dispose(&self) {}
fn int main()
{
    tasks::Task{Resource} task;
    Resource copied = task.read_result()!!;
    return (int)copied.id;
}
