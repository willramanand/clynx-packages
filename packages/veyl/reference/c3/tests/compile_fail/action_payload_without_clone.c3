module action_missing_clone_failure;
import gpui,gpui::typed_action;
struct Owned {uint value;}
fn void Owned.dispose(&self){}
fn bool Owned.equals(self,Owned other)=>self.value==other.value;
fn void reject(gpui::App* app){(void)typed_action::declare{Owned}(app,{.name="Owned",.no_json=true});}
