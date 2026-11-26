module invalid_app_action_copy;
import gpui,gpui::app_action,ui;
struct Resource {uint id;}
fn void Resource.dispose(&self) {}
fn int main()
{
    gpui::App app;Resource payload;
    (void)app_action::on_action{Resource}(&app,(ui::Action)1,payload,null)!!;
    return 0;
}
