// Device-space rules adapted behaviorally from pinned GPUI util.rs and taffy.rs.
// GPUI copyright 2022-2025 Zed Industries, Inc.; Apache-2.0 notice in third_party/gpui.
module ui::layout;
import std::math;
struct LayoutOptions { float scale; float rem_size; bool snap; }
const LayoutOptions DEFAULT_OPTIONS={1,16,true};
fn void? LayoutOptions.validate(self)
{
    if (!math::is_finite(self.scale) || self.scale <= 0 || !math::is_finite(self.rem_size) || self.rem_size <= 0) return INVALID_OPTIONS~;
}
fn float half_toward_zero(float value) @private => math::copysign(math::ceil(math::abs(value)-0.5f),value);
fn float? device_length(float value, LayoutOptions options, bool stroke=false) @private
{
    double product=(double)value*options.scale;
    if (!math::is_finite(product) || math::abs(product) > (double)math::FLOAT_MAX) return INVALID_LAYOUT~;
    float result=(float)product;
    if (options.snap)
    {
        result=half_toward_zero(result);
        if (stroke && value > 0 && result < 1) result=1;
    }
    return result;
}
fn float? rem_length(float value, LayoutOptions options) @private
{
    double product=(double)value*options.rem_size;
    if (!math::is_finite(product) || math::abs(product) > (double)math::FLOAT_MAX) return INVALID_LAYOUT~;
    return (float)product;
}
fn Dimension? device_dimension(Dimension value, LayoutOptions options) @private
{
    if (value.kind == DimensionKind.REM) value=pixels(rem_length(value.value,options)!);
    if (value.kind == DimensionKind.PIXELS) value.value=device_length(value.value,options)!;
    return value;
}
fn Metric? device_metric(Metric value, LayoutOptions options, bool stroke=false) @private
{
    if (value.kind == MetricKind.REM) value=metric_pixels(rem_length(value.value,options)!);
    if (value.kind == MetricKind.PIXELS) value.value=device_length(value.value,options,stroke)!;
    return value;
}
fn Margin? device_margin(Margin value, LayoutOptions options) @private
{
    if (value.kind == MarginKind.REM) value=margin_pixels(rem_length(value.value,options)!);
    if (value.kind == MarginKind.PIXELS) value.value=device_length(value.value,options)!;
    return value;
}
fn Style? resolve_style(Style style, LayoutOptions options) @private
{
    options.validate()!; style.validate()!;
    style.width=device_dimension(style.width,options)!; style.height=device_dimension(style.height,options)!;
    style.basis=device_dimension(style.basis,options)!;
    style.min_size.width=device_dimension(style.min_size.width,options)!; style.min_size.height=device_dimension(style.min_size.height,options)!;
    style.max_size.width=device_dimension(style.max_size.width,options)!; style.max_size.height=device_dimension(style.max_size.height,options)!;
    style.inset.left=device_dimension(style.inset.left,options)!; style.inset.top=device_dimension(style.inset.top,options)!;
    style.inset.right=device_dimension(style.inset.right,options)!; style.inset.bottom=device_dimension(style.inset.bottom,options)!;
    style.margin.left=device_margin(style.margin.left,options)!; style.margin.top=device_margin(style.margin.top,options)!;
    style.margin.right=device_margin(style.margin.right,options)!; style.margin.bottom=device_margin(style.margin.bottom,options)!;
    if (!style.has_padding_edges)
    { Metric uniform=metric_pixels(style.padding); style.padding_edges={uniform,uniform,uniform,uniform}; style.has_padding_edges=true; }
    style.padding_edges.left=device_metric(style.padding_edges.left,options)!; style.padding_edges.top=device_metric(style.padding_edges.top,options)!;
    style.padding_edges.right=device_metric(style.padding_edges.right,options)!; style.padding_edges.bottom=device_metric(style.padding_edges.bottom,options)!;
    style.border.left=device_metric(style.border.left,options,true)!; style.border.top=device_metric(style.border.top,options,true)!;
    style.border.right=device_metric(style.border.right,options,true)!; style.border.bottom=device_metric(style.border.bottom,options,true)!;
    if (!style.has_gap_lengths)
    { style.gap_lengths={metric_pixels(style.gap.width),metric_pixels(style.gap.height)}; style.has_gap_lengths=true; }
    style.gap_lengths.width=device_metric(style.gap_lengths.width,options)!; style.gap_lengths.height=device_metric(style.gap_lengths.height,options)!;
    style.scrollbar_width=device_metric(style.scrollbar_width,options)!;
    style.grid.columns=device_grid_tracks(style.grid.columns,options)!;
    style.grid.rows=device_grid_tracks(style.grid.rows,options)!;
    style.grid.auto_columns=device_grid_tracks(style.grid.auto_columns,options)!;
    style.grid.auto_rows=device_grid_tracks(style.grid.auto_rows,options)!;
    return style;
}
fn SpaceSize? device_space(SpaceSize value, LayoutOptions options) @private
{
    value.validate()!;
    LayoutOptions raw=options; raw.snap=false;
    if (value.width.kind == SpaceKind.DEFINITE) value.width.pixels=device_length(value.width.pixels,raw)!;
    if (value.height.kind == SpaceKind.DEFINITE) value.height.pixels=device_length(value.height.pixels,raw)!;
    return value;
}
fn float? logical_length(float value, LayoutOptions options) @private
{
    double result=(double)value/options.scale;
    if (!math::is_finite(result) || math::abs(result) > (double)math::FLOAT_MAX) return INVALID_LAYOUT~;
    return (float)result;
}
fn Measurement? logical_measurement(Measurement input, LayoutOptions options) @private
{
    input.validate()!;
    if (input.known.width.known) input.known.width.pixels=logical_length(input.known.width.pixels,options)!;
    if (input.known.height.known) input.known.height.pixels=logical_length(input.known.height.pixels,options)!;
    if (input.available.width.kind == SpaceKind.DEFINITE) input.available.width.pixels=logical_length(input.available.width.pixels,options)!;
    if (input.available.height.kind == SpaceKind.DEFINITE) input.available.height.pixels=logical_length(input.available.height.pixels,options)!;
    return input;
}
fn Size? device_measurement(Size value, LayoutOptions options) @private
{
    value.validate()!;
    LayoutOptions raw=options; raw.snap=false;
    Size result={device_length(value.width,raw)!,device_length(value.height,raw)!};
    if (options.snap) { result.width=math::ceil(result.width); result.height=math::ceil(result.height); }
    result.validate()!;
    return result;
}
