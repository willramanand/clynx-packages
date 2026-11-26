// Original physical-edge margin layout; selected behavior/source map in docs.
module ui::elements;
import ui, std::math;
enum MarginKind { PIXELS, PERCENT, AUTO, REM }
struct Margin { MarginKind kind; float value; }
struct Margins { Margin left, top, right, bottom; }
struct ResolvedMargins @private { double left, top, right, bottom; }
fn Margin margin_px(float value) => {.value=value};
fn Margin margin_percent(float fraction) => {MarginKind.PERCENT,fraction};
fn Margin margin_rem(float value) => {.kind=MarginKind.REM,.value=value};
fn Margin margin_auto() => {.kind=MarginKind.AUTO};
fn Element Element.margin(self, Margin value) { self.margin_edges={value,value,value,value}; return self; }
fn Element Element.margins(self, Margins value) { self.margin_edges=value; return self; }
fn Element Element.margin_x(self, Margin value) { self.margin_edges.left=value; self.margin_edges.right=value; return self; }
fn Element Element.margin_y(self, Margin value) { self.margin_edges.top=value; self.margin_edges.bottom=value; return self; }
fn Element Element.margin_left(self, Margin value) { self.margin_edges.left=value; return self; }
fn Element Element.margin_top(self, Margin value) { self.margin_edges.top=value; return self; }
fn Element Element.margin_right(self, Margin value) { self.margin_edges.right=value; return self; }
fn Element Element.margin_bottom(self, Margin value) { self.margin_edges.bottom=value; return self; }
fn bool valid_margin(Margin value) @private => value.kind >= MarginKind.PIXELS && value.kind <= MarginKind.REM && math::is_finite(value.value);
fn bool valid_margins(Margins value) @private => valid_margin(value.left) && valid_margin(value.top) && valid_margin(value.right) && valid_margin(value.bottom);
fn double? margin_value(Margin value, float width) @private
{
    if (value.kind == MarginKind.AUTO) return 0;
    if(value.kind==MarginKind.REM)value=margin_px(value.value*ui::layout::DEFAULT_OPTIONS.rem_size);
    double result=value.kind == MarginKind.PERCENT ? (double)value.value*width :
        math::copysign(math::ceil(math::abs(value.value)-0.5f),value.value);
    if (!math::is_finite(result) || result > (double)math::FLOAT_MAX || result < -(double)math::FLOAT_MAX) return INVALID_ELEMENT~;
    return result;
}
fn ResolvedMargins? resolve_margins(Margins value, float width) @private =>
    {margin_value(value.left,width)!,margin_value(value.top,width)!,margin_value(value.right,width)!,margin_value(value.bottom,width)!};
fn double horizontal_margin(ResolvedMargins value) @private => value.left+value.right;
fn double vertical_margin(ResolvedMargins value) @private => value.top+value.bottom;
fn void scroll_extent(NodeData* node, double* left, double* right, double* top, double* bottom) @private
{
    double far_x=(double)node.bounds.x+node.bounds.width;
    double outer_right=far_x+node.margin.right;
    double outer_left=(double)node.bounds.x-node.margin.left;
    if (far_x > *right) *right=far_x;
    if (outer_right > *right) *right=outer_right;
    if (node.bounds.x < *left) *left=node.bounds.x;
    if (outer_left < *left) *left=outer_left;
    double end=(double)node.bounds.y+node.bounds.height;
    double outer_end=end+node.margin.bottom;
    double outer_start=(double)node.bounds.y-node.margin.top;
    if (end > *bottom) *bottom=end;
    if (outer_end > *bottom) *bottom=outer_end;
    if (node.bounds.y < *top) *top=node.bounds.y;
    if (outer_start < *top) *top=outer_start;
}
