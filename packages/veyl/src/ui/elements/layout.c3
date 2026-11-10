module ui::elements;
import ui, std::math, text;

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
fn void? measure(State* state, uint index) @private
{
    NodeData* node = &state.nodes[index];
    double main = 0;
    double cross = 0;
    uint count = 0;
    for (uint child = node.first_child; child; child = state.nodes[child - 1].next_sibling)
    {
        measure(state, child - 1)!;
        NodeData* item = &state.nodes[child - 1];
        float width = resolve_length(item.style.width_size, item.intrinsic_width, 0, true)!;
        float height = resolve_length(item.style.height_size, item.intrinsic_height, 0, true)!;
        main += node.style.is_row ? width : height;
        float item_cross = node.style.is_row ? height : width;
        if (item_cross > cross) cross = item_cross;
        count++;
    }
    if (count > 1) main += (double)(count - 1) * node.style.gap;
    double width = node.style.is_row ? main : cross;
    double height = node.style.is_row ? cross : main;
    double text_width = (double)node.text_length * 6 * node.style.scale;
    double text_height = node.text_length ? (double)7 * node.style.scale : 0;
    if (node.style.shaped)
    {
        String value = (String)state.text[node.text_offset:node.text_length];
        node.text_run = node.style.editable ? state.staging.atlas.measure(value, node.style.font_size)! : state.staging.atlas.prepare(value, node.style.font_size)!;
        text_width = node.text_run.width; text_height = node.text_run.height;
    }
    if (text_width > width) width = text_width;
    if (text_height > height) height = text_height;
    width += (double)2 * node.style.padding;
    height += (double)2 * node.style.padding;
    if (!math::is_finite(width) || !math::is_finite(height) || width > (double)math::FLOAT_MAX || height > (double)math::FLOAT_MAX) return INVALID_ELEMENT~;
    node.intrinsic_width = (float)width; node.intrinsic_height = (float)height;
}
fn void? layout_children(State* state, uint index) @private
{
    NodeData* parent = &state.nodes[index];
    ui::Rect area = content_bounds(parent);
    if (!finite_rect(area)) return INVALID_ELEMENT~;
    bool row = parent.style.is_row;
    double available = row ? area.width : area.height;
    double used = 0;
    uint count = 0;
    // Resolve bases first. Fixed items keep their sizes when content overflows.
    for (uint child = parent.first_child; child; child = state.nodes[child - 1].next_sibling)
    {
        NodeData* node = &state.nodes[child - 1];
        float width = resolve_length(node.style.width_size, node.intrinsic_width, area.width)!;
        float height = resolve_length(node.style.height_size, node.intrinsic_height, area.height)!;
        if (parent.style.alignment == Align.STRETCH)
        {
            if (row && node.style.height_size.kind == Sizing.CONTENT) height = bounded(node.style.height_size, area.height);
            if (!row && node.style.width_size.kind == Sizing.CONTENT) width = bounded(node.style.width_size, area.width);
        }
        node.bounds = {.width = width, .height = height};
        used += row ? width : height;
        count++;
    }
    if (count > 1) used += (double)(count - 1) * parent.style.gap;
    double remaining = available > used ? available - used : 0;
    // Freeze max-constrained items and redistribute their unused share.
    bool[LIMIT] frozen;
    for (uint pass = 0; pass < count && remaining > 0; pass++)
    {
        double weights = 0;
        for (uint child = parent.first_child; child; child = state.nodes[child - 1].next_sibling)
        {
            if (!frozen[child - 1]) weights += state.nodes[child - 1].style.grow_weight;
        }
        if (!weights) break;
        double charged = 0;
        bool hit_limit = false;
        for (uint child = parent.first_child; child; child = state.nodes[child - 1].next_sibling)
        {
            NodeData* node = &state.nodes[child - 1];
            if (frozen[child - 1] || !node.style.grow_weight) continue;
            Length size = row ? node.style.width_size : node.style.height_size;
            float prior = row ? node.bounds.width : node.bounds.height;
            double target = prior + remaining * ((double)node.style.grow_weight / weights);
            if (size.constrained && target >= size.max)
            {
                target = size.max; frozen[child - 1] = true; hit_limit = true;
            }
            float next = (float)target;
            if (!math::is_finite(next)) return INVALID_ELEMENT~;
            charged += (double)next - prior;
            if (row) { node.bounds.width = next; }
            else { node.bounds.height = next; }
        }
        remaining = remaining > charged ? remaining - charged : 0;
        if (!hit_limit || charged <= 0) break;
    }
    double extra_gap = 0;
    double offset = 0;
    if (parent.style.justification == Justify.CENTER) offset = remaining / 2;
    if (parent.style.justification == Justify.END) offset = remaining;
    if (parent.style.justification == Justify.SPACE_BETWEEN && count > 1) extra_gap = remaining / (double)(count - 1);
    double cursor = (row ? area.x : area.y) + offset;
    double bottom = area.y;
    for (uint child = parent.first_child; child; child = state.nodes[child - 1].next_sibling)
    {
        NodeData* node = &state.nodes[child - 1];
        double cross_space = row ? (double)area.height - node.bounds.height : (double)area.width - node.bounds.width;
        if (cross_space < 0) cross_space = 0;
        double cross_offset = 0;
        if (parent.style.alignment == Align.CENTER) cross_offset = cross_space / 2;
        if (parent.style.alignment == Align.END) cross_offset = cross_space;
        node.bounds.x = (float)(row ? cursor : area.x + cross_offset);
        node.bounds.y = (float)(row ? area.y + cross_offset : cursor);
        if (!finite_rect(node.bounds)) return INVALID_ELEMENT~;
        node.layout_bounds = node.bounds;
        layout_children(state, child - 1)!;
        double edge = (double)node.bounds.y + node.bounds.height;
        if (edge > bottom) bottom = edge;
        cursor += (row ? node.bounds.width : node.bounds.height) + (double)parent.style.gap + extra_gap;
        if (!math::is_finite(cursor)) return INVALID_ELEMENT~;
    }
    double overflow = bottom - ((double)area.y + area.height);
    if (overflow > (double)math::FLOAT_MAX) return INVALID_ELEMENT~;
    parent.scroll_max = overflow > 0 ? (float)overflow : 0;
}
fn void? Frame.layout(self)
{
    State* state = require_phase(self, Phase.BUILD)!;
    state.staging.reset_text()!;
    measure(state, 0)!;
    layout_children(state, 0)!;
    state.phase = Phase.LAYOUT;
}
fn ui::Rect content_bounds(NodeData* node) @private
{
    float width = node.bounds.width - 2 * node.style.padding;
    float height = node.bounds.height - 2 * node.style.padding;
    return {node.bounds.x + node.style.padding, node.bounds.y + node.style.padding,
            width > 0 ? width : 0, height > 0 ? height : 0};
}
