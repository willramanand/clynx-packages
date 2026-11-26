module invalid_background_result;
import gpui::background;
struct Resource { uint id; }
fn void Resource.dispose(&self) {}
fn int main()
{
    background::Context{uint,Resource} context; context.complete({1})!!;
    return 0;
}
