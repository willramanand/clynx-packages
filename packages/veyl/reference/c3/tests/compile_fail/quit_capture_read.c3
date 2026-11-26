module quit_capture_read_rejection;
import gpui,gpui::app_quit,gpui::app_quit_values;
struct Owned { uint value; }
fn void Owned.dispose(&self){*self={};}
fn void? callback(app_quit_values::View{Owned} capture,gpui::QuitContext context)
{(void)context;Owned invalid=capture.read()!;(void)invalid;}
fn void main(){gpui::App app;app.init()!!;Owned owned={1};(void)app_quit::adopt{Owned}(&app,&owned,&callback)!!;}
