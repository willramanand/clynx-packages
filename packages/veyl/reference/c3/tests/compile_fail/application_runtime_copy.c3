module application_runtime_copy;
import gpui, gpui::entity, platform::application;
fn void reject_copy(gpui::App* app,entity::Entity{application::Runtime} owner)
{
    application::Runtime copied=owner.read(app)!!;
}
