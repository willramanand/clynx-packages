module element_listener_capture_read;
import input::listeners::capture;
struct Payload {uint value;}
fn void Payload.dispose(&self){*self={};}
fn void reject_copy(capture::View{uint,Payload} view){Payload copied=view.read()!!;}
