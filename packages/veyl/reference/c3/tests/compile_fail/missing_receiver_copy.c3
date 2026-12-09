module missing_receiver_copy;
import gpui, gpui::entity, text;
fn void reject_copy(gpui::App* app,entity::Entity{text::MissingGlyphReceiver} owner)
{
    text::MissingGlyphReceiver copied=owner.read(app)!!;
}
