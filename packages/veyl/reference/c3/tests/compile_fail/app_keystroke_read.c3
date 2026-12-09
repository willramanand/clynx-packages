module app_keystroke_read;
import gpui::app_keystroke_capture;
struct Owned {uint value;}
fn void Owned.dispose(&self){self.value=0;}
fn void reject(app_keystroke_capture::View{Owned} capture){Owned value=capture.read()!!;}
