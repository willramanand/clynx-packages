module invalid_background_set;
import gpui::background;
struct Resource { uint id; }
fn void Resource.dispose(&self) {}
fn int main()
{
    background::Context{Resource,uint} context;
    context.set({.id=1})!!; return 0;
}
