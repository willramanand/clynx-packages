module pending_capture_plain;
import gpui,gpui::entity,gpui::window_pending_observation,gpui::lifecycle_values,ui::windows;
struct Target {uint value;}
struct Owned {uint value;}
fn void Owned.dispose(&self){self.value=0;}
fn void? changed(lifecycle_values::View{Owned} capture,windows::PendingInputChange change,entity::Context{Target} model,windows::Context window){}
fn void reject(gpui::App* app,entity::Entity{Target} target,windows::VisualOrigin origin,Owned payload)
{(void)window_pending_observation::observe{Target,Owned}(app,target,origin,payload,&changed)!!;}
