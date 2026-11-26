module app_keystroke_plain;
import gpui,gpui::app_keystroke_observation,gpui::app_keystroke_capture,gpui::keystroke_values,ui::windows;
struct Owned {uint value;}
fn void Owned.dispose(&self){self.value=0;}
fn void? callback(app_keystroke_capture::View{Owned} capture,keystroke_values::AppView report,gpui::App* app,windows::Context window){}
fn void reject(gpui::App* app,Owned value){(void)app_keystroke_observation::observe{Owned}(app,value,&callback)!!;}
