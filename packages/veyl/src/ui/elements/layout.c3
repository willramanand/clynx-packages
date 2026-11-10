module ui::elements;
import ui, std::math, text;
import ui::list @public;

fn float bounded(Length length, float value) @private
{
    if (!length.constrained) return value;
    if (value < length.min) return length.min;
    return value > length.max ? length.max : value;
}
fn float? resolve_length(Length length, float intrinsic, float available, bool intrinsic_pass = false) @private
{
    double value = intrinsic;
    if (length.kind == Sizing.PIXELS) value = length.value;
    if (length.kind == Sizing.PERCENT) value = intrinsic_pass ? 0 : (double)length.value * available;
    // Reject overflow even if a max constraint could conceal an invalid calculation.
    if (!math::is_finite(value) || value > (double)math::FLOAT_MAX || value < 0) return INVALID_ELEMENT~;
    return bounded(length, (float)value);
}
fn bool? measure(State* state, uint index, bool responsive = false) @private
{
    NodeData* node = &state.nodes[index];
    bool changed = false;
    double main = 0;
    double cross = 0;
    uint count = 0;
    for (uint child = node.first_child; child; child = state.nodes[child - 1].next_sibling)
    {
        if (measure(state, child - 1, responsive)!) changed = true;
        NodeData* item = &state.nodes[child - 1];
        if (item.style.placement == Placement.ABSOLUTE) continue;
        float width = resolve_length(item.style.width_size, item.intrinsic_width, 0, true)!;
        if (state.measurement && state.measure_max_width && item.style.width_size.kind == Sizing.PERCENT && item.style.width_size.value > 0)
        { width=bounded(item.style.width_size,item.intrinsic_width); }
        float height = resolve_length(item.style.height_size, item.intrinsic_height, 0, true)!;
        ResolvedMargins margins=resolve_margins(item.style.margin_edges,0)!;
        double outer_width=(double)width+horizontal_margin(margins);
        double outer_height=(double)height+vertical_margin(margins);
        main += node.style.is_row ? outer_width : outer_height;
        double item_cross = node.style.is_row ? outer_height : outer_width;
        if (item_cross > cross) cross = item_cross;
        count++;
    }
    if (count > 1) main += (double)(count - 1) * node.style.gap;
    double width = node.style.is_row ? main : cross;
    double height = node.style.is_row ? cross : main;
    if (node.uniform)
    {
        width=uniform_intrinsic_width(node);
        height=node.uniform_options.sizing == UniformSizing.INFER ? uniform_extent(node.uniform_spec) : 0;
    }
    if (node.variable)
    {
        ui::list::Summary summary=node.variable_capture.data.tree[1].summary;
        width=node.variable_options.sizing == ListSizing.INFER ? summary.width : 0;
        height=node.variable_options.sizing == ListSizing.INFER ? summary.height : 0;
    }
    double text_width = (double)node.text_length * 6 * node.style.scale;
    double text_height = node.text_length ? (double)7 * node.style.scale : 0;
    if (node.style.shaped)
    {
        String value = (String)state.text[node.text_offset:node.text_length];
        if (!responsive) node.text_run = node.style.editable ? state.staging.atlas.measure(value, node.style.font_size)! : state.staging.atlas.prepare(value, node.style.font_size)!;
        text_width = node.text_run.width; text_height = node.text_run.height;
    }
    if (text_width > width) width = text_width;
    if (text_height > height) height = text_height;
    if (node.style.has_image)
    {
        if (node.image_run.width > width) width = node.image_run.width;
        if (node.image_run.height > height) height = node.image_run.height;
    }
    width += (double)2 * node.style.padding;
    height += (double)2 * node.style.padding;
    if (!math::is_finite(width) || !math::is_finite(height) || width > (double)math::FLOAT_MAX || height > (double)math::FLOAT_MAX) return INVALID_ELEMENT~;
    // A wrapper's measured cross dimension depends on its assigned main size.
    // Carry that natural result upward without treating allocated flex growth or
    // stretch as intrinsic content. Percent contributions remain zero above.
    if (responsive && node.style.wraps && node.wrap_measured)
    {
        if (node.style.is_row && node.style.height_size.kind == Sizing.CONTENT) height = node.wrap_cross;
        if (!node.style.is_row && node.style.width_size.kind == Sizing.CONTENT) width = node.wrap_cross;
    }
    if (node.intrinsic_width != (float)width || node.intrinsic_height != (float)height) changed = true;
    node.intrinsic_width = (float)width; node.intrinsic_height = (float)height;
    return changed;
}
fn void? layout_children(State* state, uint index) @private
{
    NodeData* parent = &state.nodes[index];
    ui::Rect area = content_bounds(parent);
    if (!finite_rect(area)) return INVALID_ELEMENT~;
    if (parent.uniform) { layout_uniform(state,index,area)!; return; }
    if (parent.variable) { layout_variable(state,index,area)!; return; }
    bool row = parent.style.is_row;
    FlexLine[LIMIT] lines;
    uint count = prepare_lines(state, index, area, lines[..])!;
    double cross_cursor = row ? area.y : area.x;
    bool reverse_cross = parent.style.wrap_reverses;
    if (reverse_cross) cross_cursor += row ? area.height : area.width;
    LineSpacing spacing = line_spacing(parent, area, lines[:count]);
    cross_cursor += reverse_cross ? -spacing.offset : spacing.offset;
    double bottom = area.y;
    double top = area.y;
    double left=area.x; double right=area.x;
    for (uint i = 0; i < count; i++)
    {
        FlexLine line = lines[i];
        if (reverse_cross) cross_cursor -= line.cross;
        double extra_gap = 0;
        double offset = 0;
        if (parent.style.justification == Justify.CENTER) offset = line.remaining / 2;
        if (parent.style.justification == Justify.END) offset = line.remaining;
        if (parent.style.justification == Justify.SPACE_BETWEEN && line.count > 1) extra_gap = line.remaining / (double)(line.count - 1);
        bool reverse = parent.style.reverses;
        double cursor = (row ? area.x : area.y) + (reverse ? (row ? area.width : area.height) - offset : offset);
        for (uint child = line.first; child != line.end; child = flow_next(state, child))
        {
            NodeData* node = &state.nodes[child - 1];
            resolve_cross_auto(node,row,line.cross)!;
            double cross_space = line.cross - (row ? node.bounds.height : node.bounds.width)-cross_margin(node,row);
            if (cross_space < 0) cross_space = 0;
            double cross_shift = cross_auto(node,row) ? 0 : cross_offset(parent, node, cross_space);
            cross_shift += row ? node.margin.top : node.margin.left;
            double main_size = row ? node.bounds.width : node.bounds.height;
            double start_margin=row ? node.margin.left : node.margin.top;
            double end_margin=row ? node.margin.right : node.margin.bottom;
            double main_origin=reverse ? cursor-end_margin-main_size : cursor+start_margin;
            node.bounds.x = (float)(row ? main_origin : cross_cursor + cross_shift);
            node.bounds.y = (float)(row ? cross_cursor + cross_shift : main_origin);
            relative_position(node, area)!;
            if (!finite_rect(node.bounds)) return INVALID_ELEMENT~;
            node.layout_bounds = node.bounds;
            layout_children(state, child - 1)!;
            scroll_extent(node,&left,&right,&top,&bottom);
            double gap = (double)parent.style.gap + extra_gap;
            double advance=main_size+start_margin+end_margin+gap;
            cursor += reverse ? -advance : advance;
            if (!math::is_finite(cursor)) return INVALID_ELEMENT~;
        }
        double line_gap = parent.style.wraps ? (double)parent.style.line_gap + spacing.gap : 0;
        cross_cursor += reverse_cross ? -line_gap : line.cross + line_gap;
        if (!math::is_finite(cross_cursor)) return INVALID_ELEMENT~;
    }
    for (uint child = parent.first_child; child; child = state.nodes[child - 1].next_sibling)
    {
        NodeData* node = &state.nodes[child - 1];
        if (node.style.placement != Placement.ABSOLUTE) continue;
        absolute_position(state, child, area)!;
        node.layout_bounds = node.bounds;
        layout_children(state, child - 1)!;
        scroll_extent(node,&left,&right,&top,&bottom);
    }
    double overflow = bottom - ((double)area.y + area.height);
    if (overflow > (double)math::FLOAT_MAX) return INVALID_ELEMENT~;
    parent.scroll_max = overflow > 0 ? (float)overflow : 0;
    double leading = ((parent.style.reverses && !row) || (reverse_cross && row)) ? top - area.y : 0;
    if (leading < -(double)math::FLOAT_MAX) return INVALID_ELEMENT~;
    parent.scroll_min = (float)leading;
    double overflow_x=right-((double)area.x+area.width);
    double leading_x=((parent.style.reverses && row) || (reverse_cross && !row)) ? left-area.x : 0;
    if (overflow_x > (double)math::FLOAT_MAX || leading_x < -(double)math::FLOAT_MAX) return INVALID_ELEMENT~;
    parent.scroll_max_x=overflow_x > 0 ? (float)overflow_x : 0;
    parent.scroll_min_x=(float)leading_x;
}
fn void? Frame.layout(self)
{
    State* state = require_phase(self, Phase.BUILD)!;
    if (state.uniform_build) return WRONG_PHASE~;
    state.staging.reset_text()!;
    (void)measure(state, 0)!;
    // Reconcile width-dependent heights / height-dependent widths through
    // content ancestors. All work remains staging-only. The fixed node limit
    // bounds attempts; unsupported cyclic dependencies fail explicitly.
    for (uint pass = 0; pass < LIMIT; pass++)
    {
        for (uint i = 0; i < state.node_count; i++) state.nodes[i].wrap_measured = false;
        layout_children(state, 0)!;
        if (!measure(state, 0, true)!) { state.phase = Phase.LAYOUT; return; }
    }
    return LAYOUT_UNSTABLE~;
}
fn ui::Rect content_bounds(NodeData* node) @private
{
    float width = node.bounds.width - 2 * node.style.padding;
    float height = node.bounds.height - 2 * node.style.padding;
    return {node.bounds.x + node.style.padding, node.bounds.y + node.style.padding,
            width > 0 ? width : 0, height > 0 ? height : 0};
}
