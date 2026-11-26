module pending_capture_read;
import gpui::lifecycle_values;
struct Owned {uint value;}
fn void Owned.dispose(&self){self.value=0;}
fn void reject(lifecycle_values::View{Owned} capture){Owned copy=capture.read()!!;}
