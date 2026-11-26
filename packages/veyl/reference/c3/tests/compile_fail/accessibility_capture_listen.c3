module accessibility_capture_listen;
import accessibility, accessibility::action_values, accessibility::action_handlers;
struct Resource { uint id; }
fn void Resource.dispose(&self) { *self={}; }
fn void? callback(action_values::View{Resource} capture,accessibility::Store* store,accessibility::ActionRequest request) {}
fn void reject_copy(accessibility::Frame frame)
{
    action_handlers::listen{Resource}(frame,accessibility::ROOT,accessibility::Action.CLICK,{1},&callback)!!;
}
