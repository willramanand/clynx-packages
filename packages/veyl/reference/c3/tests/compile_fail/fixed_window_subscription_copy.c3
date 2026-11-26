module fixed_window_subscription_copy;
import gpui,gpui::entity,gpui::window_observer_values,gpui::event_values,ui::window_subscription,ui::windows;
struct Model {uint value;}
struct Event {uint value;}
struct Resource {uint value;}
fn void Resource.dispose(&self){*self={};}
fn void? callback(window_observer_values::View{Resource} capture,entity::WeakEntity{Model} source,event_values::View{Event} event,windows::Context window){}
fn void reject_copy(gpui::App* app,entity::Entity{Model} source,windows::VisualOrigin origin)
{(void)window_subscription::subscribe{Model,Event,Resource}(app,source,origin,{1},&callback)!!;}
