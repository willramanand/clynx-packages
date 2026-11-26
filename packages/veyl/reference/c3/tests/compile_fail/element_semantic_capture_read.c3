module element_semantic_capture_read;
import ui::accessibility::capture;
struct Payload {uint value;}
fn void Payload.dispose(&self){*self={};}
fn void reject(capture::View{uint,Payload} view){Payload copied=view.read()!!;}
