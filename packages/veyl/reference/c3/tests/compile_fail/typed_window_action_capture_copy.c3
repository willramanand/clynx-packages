module invalid_typed_window_copy;
import gpui::entity,ui::window::typed_actions,ui::windows;
struct Model {uint value;}
struct Resource {uint id;}
fn void Resource.dispose(&self) {}
fn int main()
{
    windows::AnyWindowHandle window;entity::Entity{Model} target;Resource payload;
    (void)typed_actions::on_typed_action{Model,Resource}(window,target,payload,null)!!;
    return 0;
}
