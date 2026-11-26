module fixed_window_observer_copy;
import gpui,gpui::entity,gpui::window_observer_values,ui::window_observation,ui::windows;
struct Model {uint value;}
struct Resource {uint value;}
fn void Resource.dispose(&self){*self={};}
fn void? callback(window_observer_values::View{Resource} capture,entity::WeakEntity{Model} source,windows::Context window){}
fn void reject_copy(gpui::App* app,entity::Entity{Model} source,windows::VisualOrigin origin)
{(void)window_observation::observe{Model,Resource}(app,source,origin,{1},&callback)!!;}
