// Deterministic test-only backend for ownership checks, not a layout implementation.
module ui::layout::backend @private;
import ui::layout @public;
alias ly=module ui::layout;
fn void? calculate(ly::ComputeNode[] nodes, ly::SpaceSize available, void* context, ly::MeasureCall measure, ly::LayoutOptions options, ly::Bounds[] output)
{
    foreach (index, node : nodes)
    {
        ly::Style style=node.style;
        ly::Size size=ly::device_measurement(style.intrinsic,options)!;
        ly::KnownSize known;
        if (style.width.kind == ly::DimensionKind.PIXELS) { known.width=ly::known(style.width.value); size.width=style.width.value; }
        if (style.height.kind == ly::DimensionKind.PIXELS) { known.height=ly::known(style.height.value); size.height=style.height.value; }
        if (node.measured)
        { ly::Measurement input=ly::logical_measurement({(uint)index,known,available},options)!; size=ly::device_measurement(measure(context,node.id,input)!,options)!; }
        output[index]={0,0,size.width,size.height};
    }
}
