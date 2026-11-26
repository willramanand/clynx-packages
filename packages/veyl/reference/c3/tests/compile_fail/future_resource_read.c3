module invalid_future_read;
import gpui::future;
struct Resource { uint id; }
fn void Resource.dispose(&self) {}
fn int main()
{
    future::Context{Resource, uint} context;
    Resource copied = context.read()!!;
    return (int)copied.id;
}
