module quit_capture_plain_rejection;
import gpui,gpui::app_quit,gpui::app_quit_values;
struct Owned { uint value; }
fn void Owned.dispose(&self){*self={};}
fn void? callback(app_quit_values::View{Owned} capture,gpui::QuitContext context)
{(void)capture;(void)context;}
fn void main(){gpui::App app;app.init()!!;(void)app_quit::subscribe{Owned}(&app,{1},&callback)!!;}
