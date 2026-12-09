module testing_context_copy;
import gpui, gpui::entity, testing;
fn void reject_copy(gpui::App* app,entity::Entity{testing::Context} owner)
{
    testing::Context copied=owner.read(app)!!;
}
