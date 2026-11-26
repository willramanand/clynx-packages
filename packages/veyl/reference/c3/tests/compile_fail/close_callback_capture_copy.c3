module close_callback_capture_copy;
import gpui::entity,ui::windows,ui::window::should_close,ui::window::close_capture;
struct Model {uint value;}
struct Resource {uint value;}
fn void Resource.dispose(&self){*self={};}
fn bool? callback(close_capture::View{Resource} capture,entity::Context{Model} model,windows::Context window){return false;}
fn void reject_copy(windows::AnyWindowHandle window,entity::Entity{Model} target)
{(void)should_close::on_should_close{Model,Resource}(window,target,{1},&callback)!!;}
