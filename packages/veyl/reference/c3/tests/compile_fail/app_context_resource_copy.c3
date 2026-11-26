module app_context_resource_copy;
import gpui, gpui::entity, gpui::app_context;
struct Resource { uint value; }
fn void Resource.dispose(&self) { *self={}; }
fn void reject_copy(gpui::App* app,gpui::entity::Store{Resource}* store)
{
    Resource value;
    (void)gpui::app_context::new{Resource}(app,store,value)!!;
}
