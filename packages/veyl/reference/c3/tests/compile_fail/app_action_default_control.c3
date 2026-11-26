module invalid_app_default_control;
import gpui;
fn void main()
{
    gpui::AppActionControl control;
    control.prevent_default()!!;
}
