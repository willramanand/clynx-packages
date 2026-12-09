module key_intercept_plain;
import gpui,gpui::keystroke_interception,gpui::key_intercept_capture,gpui::key_intercept_values,ui::windows;
struct Owned {uint value;}
fn void Owned.dispose(&self){self.value=0;}
fn void? callback(key_intercept_capture::View{Owned} capture,key_intercept_values::View event,windows::KeyControl control,gpui::App* app,windows::Context window){}
fn void reject(gpui::App* app,Owned value){(void)keystroke_interception::intercept{Owned}(app,value,&callback)!!;}
