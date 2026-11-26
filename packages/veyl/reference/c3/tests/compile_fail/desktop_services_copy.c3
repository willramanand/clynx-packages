module desktop_services_copy;
import gpui, gpui::entity, platform::services;
fn void reject_copy(gpui::App* app,entity::Entity{services::Context} owner)
{
    services::Context copied=owner.read(app)!!;
}
