module element_listener_bind;
import gpui::entity,input::listeners,input::listeners::capture;
struct Payload {uint value;}
fn void Payload.dispose(&self){*self={};}
fn void reject_copy(listeners::Registry* registry,entity::WeakEntity{uint} target,Payload value,capture::Callback{uint,Payload} callback)
{(void)capture::bind{uint,Payload}(registry,listeners::click(),target,value,callback)!!;}
