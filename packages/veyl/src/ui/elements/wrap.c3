// Original bounded line planning for the C3 built-in tree. Sizing policies are
// explicit here; this does not implement Taffy's complete flexbox algorithm.
module ui::elements;
import ui, std::math;

struct FlexLine @private
{
    uint first, end, count;
    double used, cross, remaining;
}
struct LineSpacing @private { double offset, gap; }
fn double free_cross(NodeData* parent, ui::Rect area, FlexLine[] lines) @private
{
    double used = lines.len > 1 ? (double)(lines.len-1) * parent.style.line_gap : 0;
    foreach (line : lines) used += line.cross;
    double available = parent.style.is_row ? area.height : area.width;
    return available > used ? available-used : 0;
}
fn LineSpacing line_spacing(NodeData* parent, ui::Rect area, FlexLine[] lines) @private
{
    if (!parent.style.wraps || !lines.len) return {};
    double remaining = free_cross(parent, area, lines);
    bool reverse = parent.style.wrap_reverses;
    switch (parent.style.line_alignment)
    {
        case FLEX_END: return {.offset=remaining};
        case CENTER: return {.offset=remaining/2};
        case START: return {.offset=reverse ? remaining : 0};
        case END: return {.offset=reverse ? 0 : remaining};
        case SPACE_BETWEEN: return {.gap=lines.len > 1 ? remaining/(double)(lines.len-1) : 0};
        case SPACE_AROUND:
            double gap = remaining/(double)lines.len;
            return {gap/2,gap};
        case SPACE_EVENLY:
            double gap = remaining/(double)(lines.len+1);
            return {gap,gap};
        default: return {};
    }
}

fn Align cross_alignment(NodeData* parent, NodeData* node) @private =>
    node.style.has_self_alignment ? node.style.self_alignment : parent.style.alignment;
fn double cross_offset(NodeData* parent, NodeData* node, double space) @private
{
    Align alignment = cross_alignment(parent, node);
    bool reversed = parent.style.wrap_reverses;
    if (alignment == Align.CENTER) return space / 2;
    if (alignment == Align.END ||
        (alignment == Align.FLEX_END && !reversed) ||
        ((alignment == Align.FLEX_START || alignment == Align.STRETCH) && reversed)) return space;
    return 0;
}
fn bool cross_stretched(NodeData* parent, NodeData* node) @private =>
    !parent.style.wraps && !cross_auto(node,parent.style.is_row) && cross_alignment(parent, node) == Align.STRETCH &&
    (parent.style.is_row ? node.style.height_size.kind == Sizing.CONTENT : node.style.width_size.kind == Sizing.CONTENT);

fn float? wrapped_cross(State* state, uint index) @private
{
    NodeData* node = &state.nodes[index];
    bool row = node.style.is_row;
    float main = row ? node.bounds.width : node.bounds.height;
    if (node.wrap_measured && node.wrap_main == main) return node.wrap_cross;
    float inner = main - 2 * node.style.padding;
    // Intrinsic cross percentages contribute zero, just as in measure(). Actual
    // child percentages resolve against the final box in the placement pass.
    ui::Rect area = {.width = row && inner > 0 ? inner : 0, .height = !row && inner > 0 ? inner : 0};
    FlexLine[LIMIT] lines;
    uint count = prepare_lines(state, index, area, lines[..], !row)!;
    double extent = count > 1 ? (double)(count - 1) * node.style.line_gap : 0;
    for (uint i = 0; i < count; i++) extent += lines[i].cross;
    double text_cross = row ? (node.style.shaped ? node.text_run.height : (node.text_length ? 7 * (double)node.style.scale : 0)) :
        (node.style.shaped ? node.text_run.width : (double)node.text_length * 6 * node.style.scale);
    if (text_cross > extent) extent = text_cross;
    extent += 2 * (double)node.style.padding;
    if (!math::is_finite(extent) || extent > (double)math::FLOAT_MAX) return INVALID_ELEMENT~;
    Length cross = row ? node.style.height_size : node.style.width_size;
    node.wrap_cross = bounded(cross, (float)extent);
    node.wrap_main = main; node.wrap_measured = true;
    return node.wrap_cross;
}

fn void? resolve_wrapped_cross(State* state, uint child, bool fixed_cross) @private
{
    NodeData* node = &state.nodes[child - 1];
    if (!node.style.wraps || fixed_cross) return;
    Length cross = node.style.is_row ? node.style.height_size : node.style.width_size;
    if (cross.kind != Sizing.CONTENT) return;
    float value = wrapped_cross(state, child - 1)!;
    if (node.style.is_row) { node.bounds.height = value; }
    else { node.bounds.width = value; }
}

fn uint? prepare_lines(State* state, uint index, ui::Rect area, FlexLine[] lines, bool height_available=true) @private
{
    NodeData* parent = &state.nodes[index];
    bool row = parent.style.is_row;
    double available = row ? area.width : area.height;
    uint count = 0;
    for (uint child = first_flow(state, parent); child; child = flow_next(state, child))
    {
        NodeData* node = &state.nodes[child - 1];
        node.margin=resolve_margins(node.style.margin_edges,area.width)!;
        float width = resolve_length(node.style.width_size, node.intrinsic_width, area.width)!;
        float height = resolve_length(node.style.height_size, node.intrinsic_height, area.height)!;
        if (height_available) height=infer_uniform_height(node,height,(double)area.height-vertical_margin(node.margin));
        bool stretched = cross_stretched(parent, node);
        if (stretched)
        {
            if (row) { height = margin_stretch(node.style.height_size,area.height,cross_margin(node,row))!; }
            else { width = margin_stretch(node.style.width_size,area.width,cross_margin(node,row))!; }
        }
        node.bounds = {.width = width, .height = height};
        // Stretch fixes the child's own cross only when the two axes agree.
        resolve_wrapped_cross(state, child, stretched && row == node.style.is_row)!;
        double main = (row ? node.bounds.width : node.bounds.height)+main_margin(node,row);
        bool next = !count;
        if (count && parent.style.wraps) next = lines[count - 1].used + parent.style.gap + main > available;
        if (next)
        {
            if (count == lines.len) return CAPACITY~;
            if (count) lines[count - 1].end = child;
            lines[count++] = {.first = child};
        }
        FlexLine* line = &lines[count - 1];
        if (line.count) line.used += parent.style.gap;
        line.used += main; line.count++;
    }
    for (uint i = 0; i < count; i++)
    {
        FlexLine* line = &lines[i];
        line.remaining = flex_main(state, parent, row, available, line.used, line.count, line.first, line.end)!;
        main_auto(state,row,line)!;
        for (uint child = line.first; child != line.end; child = flow_next(state, child))
        {
            NodeData* node = &state.nodes[child - 1];
            // A grow/shrink change to a nested wrapper's main size can change
            // its natural cross extent. Do not undo the parent's main sizing.
            if (row == node.style.is_row) resolve_wrapped_cross(state, child, cross_stretched(parent, node))!;
            double cross = (row ? node.bounds.height : node.bounds.width)+cross_margin(node,row);
            if (cross > line.cross) line.cross = cross;
        }
        if (!parent.style.wraps) line.cross = row ? area.height : area.width;
    }
    if (parent.style.wraps && count && parent.style.line_alignment == LineAlign.STRETCH)
    {
        double extra = free_cross(parent, area, lines[:count])/(double)count;
        for (uint i = 0; i < count; i++) lines[i].cross += extra;
    }
    if (parent.style.wraps)
    {
        for (uint i = 0; i < count; i++)
        {
            FlexLine* line = &lines[i];
            for (uint child = line.first; child != line.end; child = flow_next(state, child))
            {
                NodeData* node = &state.nodes[child - 1];
                if (cross_auto(node,row) || cross_alignment(parent, node) != Align.STRETCH) continue;
                Length cross = row ? node.style.height_size : node.style.width_size;
                if (cross.kind != Sizing.CONTENT) continue;
                if (row) { node.bounds.height = margin_stretch(cross,line.cross,cross_margin(node,row))!; }
                else { node.bounds.width = margin_stretch(cross,line.cross,cross_margin(node,row))!; }
            }
        }
    }
    return count;
}
