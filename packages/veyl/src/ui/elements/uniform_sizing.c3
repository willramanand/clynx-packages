// Original C3 adaptation of selected GPUI ListSizingBehavior / UniformList layout.
// Zed f0d896f2c18a543335eb155f729d36b624695591, elements/list.rs
// blob 070d4b081eadd13fde1726792b01d557f1964653; uniform_list.rs
// blob ad31cda493de9cbd6b7bc9a8bca60fa7288ac48e. No Rust text copied.
module ui::elements;
import ui, std::math;

alias UniformSizing=ListSizing;
fn float uniform_intrinsic_width(NodeData* node) @private
{
    if (node.uniform_options.sizing == UniformSizing.AUTO || !node.uniform_spec.count) return 0;
    if (node.uniform_options.horizontal == UniformWidth.UNCONSTRAINED) return uniform_natural_width(node);
    return node.uniform_measurement.natural_width;
}
fn float infer_uniform_height(NodeData* node, float height, double available) @private
{
    if ((!node.uniform || node.uniform_options.sizing != UniformSizing.INFER) &&
        (!node.variable || node.variable_options.sizing != ListSizing.INFER)) return height;
    if (node.style.height_size.kind != Sizing.CONTENT) return height;
    if (available < 0) available=0;
    if (height > available) height=(float)available;
    return bounded(node.style.height_size,height);
}
fn void? relayout_measure_source(Frame source) @private
{
    State* state=validate_frame(source)!; state.phase=Phase.BUILD; source.layout()!;
}
fn void? finish_empty_measure(Frame source, Node list) @private
{
    NodeData* node=validate_node(source,list)!;
    node.uniform_spec.item_height=0;
    node.uniform_measurement={.enabled=true};
    relayout_measure_source(source)!;
    node.uniform_measure_ready=true;
}
fn void? reconcile_uniform_measure(Frame source, Node list, Frame sample, Node row, uint index, float natural_width) @private
{
    NodeData* node=validate_node(source,list)!;
    if (!math::is_finite(natural_width) || natural_width < 0) return INVALID_ELEMENT~;
    node.uniform_measurement.natural_width=natural_width;
    if (node.uniform_options.horizontal == UniformWidth.UNCONSTRAINED) node.uniform_measurement.width=natural_width;
    if (node.uniform_options.sizing == UniformSizing.INFER) relayout_measure_source(source)!;
    for (uint pass=0;pass<LIMIT;pass++)
    {
        float width=uniform_row_width(node,content_bounds(node));
        State* temporary=validate_frame(sample)!;
        temporary.nodes[0].bounds.width=width; temporary.nodes[0].layout_bounds.width=width;
        temporary.nodes[row.index].style.width_size=px(width);
        temporary.phase=Phase.BUILD; sample.layout()!;
        float height=sample.bounds(row)!.height;
        UniformListSpec spec=node.uniform_spec; spec.item_height=height;
        if (!valid_uniform_spec(spec)) return INVALID_ELEMENT~;
        node.uniform_spec=spec;
        node.uniform_measurement={index,node.uniform_options.horizontal == UniformWidth.UNCONSTRAINED ? natural_width : width,height,true,natural_width};
        relayout_measure_source(source)!;
        if (uniform_row_width(node,content_bounds(node)) == width)
        {
            node.uniform_measure_ready=true;
            return;
        }
    }
    return LAYOUT_UNSTABLE~;
}
