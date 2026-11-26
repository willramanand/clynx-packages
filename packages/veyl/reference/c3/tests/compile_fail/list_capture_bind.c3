module list_capture_bind;
import gpui::entity,ui::list::callbacks,ui::list::callbacks::capture;
struct Payload {uint value;}
fn void Payload.dispose(&self){*self={};}
fn bool? ready(capture::View{uint,Payload} view,entity::Context{uint} target,uint index){return true;}
fn void reject(callbacks::Registry* registry,entity::WeakEntity{uint} target,Payload value)
{(void)capture::bind_readiness{uint,Payload}(registry,target,value,&ready)!!;}
