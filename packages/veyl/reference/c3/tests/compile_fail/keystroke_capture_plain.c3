module keystroke_capture_plain;
import gpui,gpui::entity,gpui::keystroke_observation,gpui::lifecycle_values,gpui::keystroke_values,ui::windows;
struct Target {uint value;}
struct Owned {uint value;}
fn void Owned.dispose(&self){self.value=0;}
fn void? reported(lifecycle_values::View{Owned} capture,keystroke_values::View report,entity::Context{Target} model,windows::Context window){}
fn void reject(gpui::App* app,entity::Entity{Target} target,Owned payload)
{(void)keystroke_observation::observe{Target,Owned}(app,target,payload,&reported)!!;}
