// Original typed C3 adaptation of pinned GPUI layout fields; docs/api-audit.json.
module ui::layout;
import std::math;
enum Display : uint { FLEX, GRID, HIDDEN, BLOCK }
enum Direction : uint { ROW, COLUMN, ROW_REVERSE, COLUMN_REVERSE }
enum DimensionKind : uint { AUTO, PIXELS, PERCENT, REM }
enum MetricKind : uint { PIXELS, PERCENT, REM }
enum MarginKind : uint { PIXELS, PERCENT, REM, AUTO }
enum WrapMode : uint { NO_WRAP, WRAP, WRAP_REVERSE }
enum Position : uint { RELATIVE, ABSOLUTE }
enum Overflow : uint { VISIBLE, CLIP, HIDDEN, SCROLL }
enum Align : uint { DEFAULT, START, END, FLEX_START, FLEX_END, CENTER, BASELINE, STRETCH }
enum ContentAlign : uint { DEFAULT, START, END, FLEX_START, FLEX_END, CENTER, STRETCH, SPACE_BETWEEN, SPACE_EVENLY, SPACE_AROUND }
enum GridMin : uint { ZERO, MIN_CONTENT, MAX_CONTENT }
enum GridPlacementKind : uint { AUTO, LINE, SPAN }
struct Dimension { DimensionKind kind; float value; }
struct Metric { MetricKind kind; float value; }
struct Margin { MarginKind kind; float value; }
struct Dimensions { Dimension width; Dimension height; }
struct DimensionEdges { Dimension left; Dimension top; Dimension right; Dimension bottom; }
struct MetricSize { Metric width; Metric height; }
struct MetricEdges { Metric left; Metric top; Metric right; Metric bottom; }
struct MarginEdges { Margin left; Margin top; Margin right; Margin bottom; }
struct GridPlacement { GridPlacementKind kind; int value; }
struct GridRange { GridPlacement start; GridPlacement end; }
fn Dimension pixels(float value) => {.kind=DimensionKind.PIXELS,.value=value};
fn Dimension percent(float fraction) => {.kind=DimensionKind.PERCENT,.value=fraction};
fn Dimension rem(float value) => {.kind=DimensionKind.REM,.value=value};
fn Dimension auto_size() => {};
fn Metric metric_pixels(float value) => {.value=value};
fn Metric metric_percent(float value) => {.kind=MetricKind.PERCENT,.value=value};
fn Metric metric_rem(float value) => {.kind=MetricKind.REM,.value=value};
fn Margin margin_pixels(float value) => {.value=value};
fn Margin margin_percent(float value) => {.kind=MarginKind.PERCENT,.value=value};
fn Margin margin_rem(float value) => {.kind=MarginKind.REM,.value=value};
fn Margin margin_auto() => {.kind=MarginKind.AUTO};
fn GridPlacement grid_line(int index) => {.kind=GridPlacementKind.LINE,.value=index};
fn GridPlacement grid_span(int count) => {.kind=GridPlacementKind.SPAN,.value=count};
struct Style
{
    Display display;
    Direction direction;
    WrapMode wrap;
    Position position;
    Overflow overflow_x;
    Overflow overflow_y;
    Align align_items;
    Align align_self;
    ContentAlign align_content;
    ContentAlign justify_content;
    uint columns;
    uint rows;
    GridMin column_min;
    GridMin row_min;
    GridRange grid_column;
    GridRange grid_row;
    Dimension width;
    Dimension height;
    Dimensions min_size;
    Dimensions max_size;
    Dimension basis;
    DimensionEdges inset;
    MarginEdges margin;
    float grow;
    float shrink;
    Size gap;
    MetricSize gap_lengths;
    bool has_gap_lengths;
    float padding;
    MetricEdges padding_edges;
    bool has_padding_edges;
    MetricEdges border;
    Metric scrollbar_width;
    bool has_aspect_ratio;
    float aspect_ratio;
    Size intrinsic;
    GridOptions grid;
    Align justify_items,justify_self;
}
fn Style flex_style() => {.shrink=1};
fn void? Dimension.validate(self, bool signed_value=false)
{
    if ((uint)self.kind > (uint)DimensionKind.REM || !math::is_finite(self.value) ||
        (!signed_value && self.value < 0) || (self.kind == DimensionKind.AUTO && self.value != 0)) return INVALID_STYLE~;
}
fn void? Metric.validate(self, bool absolute_only=false)
{
    if ((uint)self.kind > (uint)MetricKind.REM || !nonnegative(self.value) ||
        (absolute_only && self.kind == MetricKind.PERCENT)) return INVALID_STYLE~;
}
fn void? Margin.validate(self)
{
    if ((uint)self.kind > (uint)MarginKind.AUTO || !math::is_finite(self.value) ||
        (self.kind == MarginKind.AUTO && self.value != 0)) return INVALID_STYLE~;
}
fn void? GridPlacement.validate(self)
{
    if ((uint)self.kind > (uint)GridPlacementKind.SPAN ||
        (self.kind == GridPlacementKind.AUTO && self.value != 0) ||
        (self.kind == GridPlacementKind.LINE && (!self.value || self.value < -65 || self.value > 65)) ||
        (self.kind == GridPlacementKind.SPAN && (self.value < 1 || self.value > 64))) return INVALID_STYLE~;
}
fn void? Style.validate(self)
{
    if ((uint)self.display > (uint)Display.BLOCK || (uint)self.direction > (uint)Direction.COLUMN_REVERSE ||
        (uint)self.wrap > (uint)WrapMode.WRAP_REVERSE || (uint)self.position > (uint)Position.ABSOLUTE ||
        (uint)self.overflow_x > (uint)Overflow.SCROLL || (uint)self.overflow_y > (uint)Overflow.SCROLL ||
        (uint)self.align_items > (uint)Align.STRETCH || (uint)self.align_self > (uint)Align.STRETCH ||
        (uint)self.align_content > (uint)ContentAlign.SPACE_AROUND || (uint)self.justify_content > (uint)ContentAlign.SPACE_AROUND ||
        self.columns > 64 || self.rows > 64 || (uint)self.column_min > (uint)GridMin.MAX_CONTENT || (uint)self.row_min > (uint)GridMin.MAX_CONTENT ||
        !nonnegative(self.grow) || !nonnegative(self.shrink) || !nonnegative(self.padding) ||
        !nonnegative(self.gap.width) || !nonnegative(self.gap.height) ||
        !nonnegative(self.intrinsic.width) || !nonnegative(self.intrinsic.height) ||
        !nonnegative(self.aspect_ratio) || (self.has_aspect_ratio ? self.aspect_ratio <= 0 : self.aspect_ratio != 0)) return INVALID_STYLE~;
    self.grid.validate()!;
    if((uint)self.justify_items>(uint)Align.STRETCH || (uint)self.justify_self>(uint)Align.STRETCH)return INVALID_STYLE~;
    self.width.validate()!; self.height.validate()!; self.basis.validate()!;
    self.min_size.width.validate()!; self.min_size.height.validate()!; self.max_size.width.validate()!; self.max_size.height.validate()!;
    self.inset.left.validate(true)!; self.inset.top.validate(true)!; self.inset.right.validate(true)!; self.inset.bottom.validate(true)!;
    self.margin.left.validate()!; self.margin.top.validate()!; self.margin.right.validate()!; self.margin.bottom.validate()!;
    self.padding_edges.left.validate()!; self.padding_edges.top.validate()!; self.padding_edges.right.validate()!; self.padding_edges.bottom.validate()!;
    self.border.left.validate(true)!; self.border.top.validate(true)!; self.border.right.validate(true)!; self.border.bottom.validate(true)!;
    self.gap_lengths.width.validate()!; self.gap_lengths.height.validate()!; self.scrollbar_width.validate(true)!;
    self.grid_column.start.validate()!; self.grid_column.end.validate()!; self.grid_row.start.validate()!; self.grid_row.end.validate()!;
}
