// Original physical-edge margin layout; selected behavior/source map in docs.
module ui::elements;
import ui, std::math;
enum MarginKind { PIXELS, PERCENT, AUTO }
struct Margin { MarginKind kind; float value; }
struct Margins { Margin left, top, right, bottom; }
struct ResolvedMargins @private { double left, top, right, bottom; }
fn Margin margin_px(float value) => {.value=value};
fn Margin margin_percent(float fraction) => {MarginKind.PERCENT,fraction};
fn Margin margin_auto() => {.kind=MarginKind.AUTO};
fn Element Element.margin(self, Margin value) { self.margin_edges={value,value,value,value}; return self; }
fn Element Element.margins(self, Margins value) { self.margin_edges=value; return self; }
fn Element Element.margin_x(self, Margin value) { self.margin_edges.left=value; self.margin_edges.right=value; return self; }
fn Element Element.margin_y(self, Margin value) { self.margin_edges.top=value; self.margin_edges.bottom=value; return self; }
fn Element Element.margin_left(self, Margin value) { self.margin_edges.left=value; return self; }
fn Element Element.margin_top(self, Margin value) { self.margin_edges.top=value; return self; }
fn Element Element.margin_right(self, Margin value) { self.margin_edges.right=value; return self; }
fn Element Element.margin_bottom(self, Margin value) { self.margin_edges.bottom=value; return self; }
fn bool valid_margin(Margin value) @private => value.kind >= MarginKind.PIXELS && value.kind <= MarginKind.AUTO && math::is_finite(value.value);
fn bool valid_margins(Margins value) @private => valid_margin(value.left) && valid_margin(value.top) && valid_margin(value.right) && valid_margin(value.bottom);
fn double? margin_value(Margin value, float width) @private
{
    if (value.kind == MarginKind.AUTO) return 0;
    double result=value.kind == MarginKind.PERCENT ? (double)value.value*width : value.value;
    if (!math::is_finite(result) || result > (double)math::FLOAT_MAX || result < -(double)math::FLOAT_MAX) return INVALID_ELEMENT~;
    return result;
}
fn ResolvedMargins? resolve_margins(Margins value, float width) @private =>
    {margin_value(value.left,width)!,margin_value(value.top,width)!,margin_value(value.right,width)!,margin_value(value.bottom,width)!};
fn double horizontal_margin(ResolvedMargins value) @private => value.left+value.right;
fn double vertical_margin(ResolvedMargins value) @private => value.top+value.bottom;
fn double main_margin(NodeData* node, bool row) @private => row ? horizontal_margin(node.margin) : vertical_margin(node.margin);
fn double cross_margin(NodeData* node, bool row) @private => row ? vertical_margin(node.margin) : horizontal_margin(node.margin);
fn uint cross_auto(NodeData* node, bool row) @private => row ?
    (uint)(node.style.margin_edges.top.kind == MarginKind.AUTO)+(uint)(node.style.margin_edges.bottom.kind == MarginKind.AUTO) :
    (uint)(node.style.margin_edges.left.kind == MarginKind.AUTO)+(uint)(node.style.margin_edges.right.kind == MarginKind.AUTO);
fn float? margin_stretch(Length size, double extent, double margins) @private
{
    double target=extent-margins;
    if (!math::is_finite(target) || target > (double)math::FLOAT_MAX) return INVALID_ELEMENT~;
    return bounded(size,target > 0 ? (float)target : 0);
}
fn void? main_auto(State* state, bool row, FlexLine* line) @private
{
    uint count=0;
    for (uint child=line.first;child != line.end;child=flow_next(state,child))
    {
        Margins value=state.nodes[child-1].style.margin_edges;
        count += row ? (uint)(value.left.kind == MarginKind.AUTO)+(uint)(value.right.kind == MarginKind.AUTO) :
            (uint)(value.top.kind == MarginKind.AUTO)+(uint)(value.bottom.kind == MarginKind.AUTO);
    }
    if (!count || !line.remaining) return;
    double share=line.remaining/(double)count;
    if (share > (double)math::FLOAT_MAX) return INVALID_ELEMENT~;
    for (uint child=line.first;child != line.end;child=flow_next(state,child))
    {
        NodeData* node=&state.nodes[child-1]; Margins value=node.style.margin_edges;
        if (row)
        {
            if (value.left.kind == MarginKind.AUTO) node.margin.left=share;
            if (value.right.kind == MarginKind.AUTO) node.margin.right=share;
        }
        else
        {
            if (value.top.kind == MarginKind.AUTO) node.margin.top=share;
            if (value.bottom.kind == MarginKind.AUTO) node.margin.bottom=share;
        }
    }
    line.remaining=0;
}
fn void? resolve_cross_auto(NodeData* node, bool row, double extent) @private
{
    uint count=cross_auto(node,row); if (!count) return;
    double size=row ? node.bounds.height : node.bounds.width;
    double start=row ? node.margin.top : node.margin.left;
    double end=row ? node.margin.bottom : node.margin.right;
    bool start_auto=(row ? node.style.margin_edges.top.kind : node.style.margin_edges.left.kind) == MarginKind.AUTO;
    double free=extent-size-start-end;
    if (free > 0)
    {
        double share=free/(double)count;
        if (start_auto) start=share;
        if ((row ? node.style.margin_edges.bottom.kind : node.style.margin_edges.right.kind) == MarginKind.AUTO) end=share;
    }
    else
    {
        // Physical block/inline start stays readable when the item overflows.
        if (start_auto) start=0;
        end=extent-size-start;
    }
    if (!math::is_finite(start) || !math::is_finite(end) || start > (double)math::FLOAT_MAX || start < -(double)math::FLOAT_MAX || end > (double)math::FLOAT_MAX || end < -(double)math::FLOAT_MAX) return INVALID_ELEMENT~;
    if (row) { node.margin.top=start; node.margin.bottom=end; }
    else { node.margin.left=start; node.margin.right=end; }
}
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
