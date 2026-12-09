module invalid_window_action_copy;
import gpui::entity,ui::window::actions,ui::windows;
struct Model {uint value;}
struct Resource {uint id;}
fn void Resource.dispose(&self) {}
fn int main()
{
    windows::AnyWindowHandle window;entity::Entity{Model} target;Resource payload;
    (void)actions::on_action{Model,Resource}(window,target,payload,null)!!;
    return 0;
}
