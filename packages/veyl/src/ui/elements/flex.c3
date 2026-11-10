// Bounded main-axis distribution for the original row/column engine. This is
// explicit resolved-basis weighting, not CSS/Taffy's full flex sizing algorithm.
module ui::elements;
import std::math;
fn void? shrink_main(State* state, NodeData* parent, bool row, double deficit, uint count) @private
{
    double[LIMIT] basis;
    bool[LIMIT] frozen;
    for (uint child = parent.first_child; child; child = state.nodes[child - 1].next_sibling)
    {
        NodeData* node = &state.nodes[child - 1];
        basis[child - 1] = (double)(row ? node.bounds.width : node.bounds.height) * node.style.shrink_weight;
    }
    for (uint pass = 0; pass < count && deficit > 0; pass++)
    {
        double weights = 0;
        for (uint child = parent.first_child; child; child = state.nodes[child - 1].next_sibling)
        {
            if (!frozen[child - 1]) weights += basis[child - 1];
        }
        if (!weights) break;
        double charged = 0;
        bool hit_limit = false;
        for (uint child = parent.first_child; child; child = state.nodes[child - 1].next_sibling)
        {
            if (frozen[child - 1] || !basis[child - 1]) continue;
            NodeData* node = &state.nodes[child - 1];
            Length size = row ? node.style.width_size : node.style.height_size;
            float prior = row ? node.bounds.width : node.bounds.height;
            double target = prior - deficit * (basis[child - 1] / weights);
            double minimum = size.constrained ? size.min : 0;
            if (target <= minimum)
            {
                target = minimum; frozen[child - 1] = true; hit_limit = true;
            }
            float next = (float)target;
            if (!math::is_finite(next) || next < 0) return INVALID_ELEMENT~;
            charged += (double)prior - next;
            if (row) { node.bounds.width = next; }
            else { node.bounds.height = next; }
        }
        deficit = deficit > charged ? deficit - charged : 0;
        if (!hit_limit || charged <= 0) break;
    }
}
fn double? flex_main(State* state, NodeData* parent, bool row, double available, double used, uint count) @private
{
    if (used > available)
    {
        shrink_main(state, parent, row, used - available, count)!;
        used = count > 1 ? (double)(count - 1) * parent.style.gap : 0;
        for (uint child = parent.first_child; child; child = state.nodes[child - 1].next_sibling)
        {
            used += row ? state.nodes[child - 1].bounds.width : state.nodes[child - 1].bounds.height;
        }
    }
    double remaining = available > used ? available - used : 0;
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
    return remaining;
}
