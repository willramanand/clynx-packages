module invalid_typed_app_action_copy;
import gpui,gpui::typed_app_action;
struct Action {uint value;}
struct Resource {uint id;}
fn void Resource.dispose(&self) {}
fn int main()
{
    gpui::App app;Resource payload;
    (void)typed_app_action::on_typed_action{Resource}(&app,Action,payload,null)!!;
    return 0;
}
