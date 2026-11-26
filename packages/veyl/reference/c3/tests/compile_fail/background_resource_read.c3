module invalid_background_read;
import gpui::background;
struct Resource { uint id; }
fn void Resource.dispose(&self) {}
fn int main()
{
    background::Context{Resource,uint} context;
    Resource copied = context.read()!!; return (int)copied.id;
}
