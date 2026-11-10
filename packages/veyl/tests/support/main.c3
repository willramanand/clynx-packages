module portable_main;
import ownership_checks, entity_checks, element_checks, scroll_checks, input_checks, layout_checks, unicode_checks, grapheme_checks, editing_checks, edit_input_checks, clipboard_checks, platform, std::io;
import composition_checks, composition_packet_checks, color_checks, key_checks, action_checks, binding_checks, shrink_checks, wrap_checks, responsive_checks;
import shape_checks, position_checks, image_checks, qoi_checks, image_decode_checks, alignment_checks, kit_button_checks;
import chord_checks;
import tree_chord_checks;
import key_text_checks;
fn int main()
{
    if (platform::capabilities().native_window || platform::capabilities().shaped_text) return 1;
    ownership_checks::run(); entity_checks::run(); element_checks::run();
    scroll_checks::run(); input_checks::run(); layout_checks::run(); unicode_checks::run();
    grapheme_checks::run();
    editing_checks::run();
    edit_input_checks::run();
    clipboard_checks::run();
    composition_checks::run();
    composition_packet_checks::run();
    color_checks::run();
    key_checks::run();
    action_checks::run();
    binding_checks::run();
    chord_checks::run();
    tree_chord_checks::run();
    key_text_checks::run();
    shrink_checks::run();
    wrap_checks::run();
    responsive_checks::run();
    shape_checks::run();
    position_checks::run();
    image_checks::run();
    qoi_checks::run();
    image_decode_checks::run();
    alignment_checks::run();
    kit_button_checks::run();
    io::printn("Portable core/UI checks passed without Windows, DirectWrite or wgpu native linkage");
    return 0;
}
