import subpixel_scene_checks, subpixel_scene_probe_checks, glyph_atlas_checks, styled_glyph_line_checks, styled_glyph_line_probe_checks;
fn void main()
{
    subpixel_scene_checks::run(); subpixel_scene_probe_checks::run(); glyph_atlas_checks::run();
    styled_glyph_line_checks::run(); styled_glyph_line_probe_checks::run();
}
