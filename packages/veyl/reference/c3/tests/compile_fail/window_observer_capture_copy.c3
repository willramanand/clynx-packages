module window_observer_capture_copy;
import gpui, gpui::entity, gpui::window_observation, gpui::window_observer_values, ui::windows;
struct Model { uint id; }
struct Resource { uint id; }
fn void Resource.dispose(&self) { *self={}; }
fn void? callback(window_observer_values::View{Resource} capture,entity::WeakEntity{Model} source,entity::Context{Model} target,windows::Context window) {}
fn void reject_copy(gpui::App* app,entity::Entity{Model} source,entity::Entity{Model} target,windows::VisualOrigin origin)
{
    (void)window_observation::observe_in{Model,Model,Resource}(app,source,target,origin,{1},&callback)!!;
}
