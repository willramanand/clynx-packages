// Original C3 adaptation of GPUI UniformList.y_flipped viewport reflection.
// Zed f0d896f2c18a543335eb155f729d36b624695591, uniform_list.rs,
// blob ad31cda493de9cbd6b7bc9a8bca60fa7288ac48e. No Rust text copied.
module ui::elements;

fn bool? ScrollHandle.uniform_flipped(self) => scroll_data(self)!.last_uniform_flipped;

fn float uniform_flip_offset(NodeData* node, ScrollData* data, float current) @private
{
    if (!data.uniform_history && node.uniform_spec.flipped) return node.scroll_max;
    double value=current;
    if (data.uniform_history && data.last_uniform_flipped != node.uniform_spec.flipped)
    { value=data.last_uniform_height-data.last_uniform_viewport-current; }
    return clamp_scroll(value,0,node.scroll_max);
}
