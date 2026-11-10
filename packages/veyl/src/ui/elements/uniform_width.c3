// Original C3 adaptation of selected GPUI ListHorizontalSizingBehavior.
// Zed f0d896f2c18a543335eb155f729d36b624695591, uniform_list.rs,
// blob ad31cda493de9cbd6b7bc9a8bca60fa7288ac48e. No Rust text copied.
module ui::elements;
import ui, std::math;

enum UniformWidth { FIT_LIST, UNCONSTRAINED }
struct UniformListOptions { UniformWidth horizontal; float content_width; UniformSizing sizing; }
fn bool valid_uniform_options(UniformListOptions options) @private =>
    options.horizontal >= UniformWidth.FIT_LIST && options.horizontal <= UniformWidth.UNCONSTRAINED &&
    options.sizing >= UniformSizing.AUTO && options.sizing <= UniformSizing.INFER &&
    math::is_finite(options.content_width) && options.content_width >= 0 &&
    (options.horizontal == UniformWidth.UNCONSTRAINED || options.content_width == 0);
fn float uniform_natural_width(NodeData* node) @private
{
    if (node.uniform_options.horizontal == UniformWidth.FIT_LIST || !node.uniform_spec.count) return 0;
    float width=node.uniform_options.content_width;
    return node.uniform_measurement.width > width ? node.uniform_measurement.width : width;
}
fn float uniform_row_width(NodeData* node, ui::Rect viewport) @private
{
    float natural=uniform_natural_width(node);
    return natural > viewport.width ? natural : viewport.width;
}
