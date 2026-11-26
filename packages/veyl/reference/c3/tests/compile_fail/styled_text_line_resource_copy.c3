module styled_text_line_copy;
import gpui, gpui::entity, text;
fn void reject_copy(gpui::App* app,entity::Entity{text::StyledTextLine} owner)
{
    text::StyledTextLine copied=owner.read(app)!!;
}
