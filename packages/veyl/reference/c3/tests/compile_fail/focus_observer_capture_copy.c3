// T196/V229: disposable focus captures require explicit adopt or clone.
module focus_observer_capture_copy;
import gpui,gpui::entity,gpui::focus_observation,gpui::lifecycle_values,ui::windows;
struct Model {uint id;}
struct Resource {uint id;}
fn void Resource.dispose(&self){*self={};}
fn void? callback(lifecycle_values::View{Resource} capture,gpui::FocusChange change,entity::Context{Model} target,windows::Context window){}
fn void reject_copy(gpui::App* app,entity::Entity{Model} target,windows::VisualOrigin origin,gpui::FocusHandle watch)
{(void)focus_observation::on_focus{Model,Resource}(app,target,origin,watch,{1},&callback)!!;}
