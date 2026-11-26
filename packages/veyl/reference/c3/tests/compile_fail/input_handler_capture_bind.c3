module invalid_input_capture_bind;
import ui::input_handler, ui::input_handler::capture, gpui::entity;
struct Resource { uint id; }
fn void Resource.dispose(&self) { *self={}; }
fn void reject_copy(input_handler::Registry* registry,entity::WeakEntity{uint} target,Resource source,capture::Callback{uint,Resource} callback)
{ (void)capture::bind{uint,Resource}(registry,target,source,callback)!!; }
