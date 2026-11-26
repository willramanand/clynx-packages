module glyph_snapshot_resource_copy;
import gpui, gpui::entity, text;
fn void reject_copy(gpui::App* app,entity::Entity{text::GlyphRasterSnapshot} owner)
{
    text::GlyphRasterSnapshot copied=owner.read(app)!!;
}
