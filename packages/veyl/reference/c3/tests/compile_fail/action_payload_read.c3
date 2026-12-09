module action_payload_read_failure;
import gpui,gpui::typed_action;
struct Owned {uint value;}
fn void Owned.dispose(&self){}
fn Owned? Owned.clone(self)=>self;
fn bool Owned.equals(self,Owned other)=>self.value==other.value;
fn void reject(typed_action::View{Owned} view){(void)view.read();}
