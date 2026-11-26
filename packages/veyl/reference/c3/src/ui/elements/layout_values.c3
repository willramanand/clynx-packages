// GPUI style.rs232-276 / taffy.rs497-515, Zed Industries f0d896f2c18a543335eb155f729d36b624695591, Apache-2.0.
module ui::elements;
import ui::layout;
fn bool valid_layout_extensions(Element e) @private
{
    ui::layout::Style probe={.min_size=e.minimum_size,.max_size=e.maximum_size,.basis=e.basis_size,
        .padding_edges=e.padding_lengths,.has_padding_edges=e.has_padding_lengths,.border=e.layout_border,
        .gap_lengths=e.gap_lengths,.has_gap_lengths=e.has_gap_lengths,.scrollbar_width=e.scrollbar_thickness,
        .aspect_ratio=e.preferred_aspect,.has_aspect_ratio=e.has_preferred_aspect};
    if(catch probe.validate())return false;return true;
}
