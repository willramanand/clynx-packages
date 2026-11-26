module element_semantic_bind;
import gpui::entity,ui::accessibility,ui::accessibility::capture,accessibility;
struct Payload {uint value;}
fn void Payload.dispose(&self){*self={};}
fn void reject(ui::accessibility::Registry* registry,entity::WeakEntity{uint} target,Payload value,capture::Callback{uint,Payload} callback)
{(void)capture::bind{uint,Payload}(registry,accessibility::Action.CLICK,target,value,callback)!!;}
