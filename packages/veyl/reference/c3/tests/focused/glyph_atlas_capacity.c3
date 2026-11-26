import glyph_atlas_capacity_checks, glyph_atlas_checks, subpixel_scene_checks, styled_glyph_line_checks;
fn void main()
{
    glyph_atlas_capacity_checks::run(); glyph_atlas_checks::run();
    subpixel_scene_checks::run(); styled_glyph_line_checks::run();
}
