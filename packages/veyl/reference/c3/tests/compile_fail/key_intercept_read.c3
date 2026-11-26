module key_intercept_read;
import gpui::key_intercept_capture;
struct Owned {uint value;}
fn void Owned.dispose(&self){self.value=0;}
fn void reject(key_intercept_capture::View{Owned} capture){Owned value=capture.read()!!;}
