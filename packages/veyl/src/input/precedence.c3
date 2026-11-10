// Original C3 bounded adaptation of pinned keymap.rs runtime candidate ordering,
// source-sensitive NoAction and targeted Unbind. Source/behavior map: docs/port-map.md.
module input::bindings;
import gpui::action;
struct Candidates { Match[LIMIT] storage; uint[LIMIT] indices; uint count; bool pending; }
fn bool valid_rule(RuleKind kind, action::Id action, bool repeatable) @private
{
    switch (kind)
    {
        case RuleKind.ACTION: return action != (action::Id)0;
        case RuleKind.NO_ACTION: return !action && !repeatable;
        case RuleKind.UNBIND: return action != (action::Id)0 && !repeatable;
        default: return false;
    }
}
struct Ranked @private { uint index, depth; }
fn bool begins(Sequence full, Sequence typed) @private
{
    if (full.count < typed.count) return false;
    for (uint i = 0; i < typed.count; i++) { if (!full.storage[i].equals(typed.storage[i])) return false; }
    return true;
}
fn Candidates? ordered_candidates(Keymap* map, Sequence keys, Context[] contexts, bool repeat, bool prefixes,
    bool pinned = false, Context scope = (Context)0) @private
{
    if (!map || !map.valid()) return INVALID_MAP~;
    if (!keys.valid() || !valid_contexts(contexts)) return INVALID_BINDING~;
    Ranked[LIMIT] exact;
    bool[LIMIT] pending;
    uint exact_count = 0;
    for (uint i = 0; i < map.count; i++)
    {
        Binding* binding = &map.entries[i];
        if ((pinned && binding.context != scope) || !begins(binding.sequence, keys)) continue;
        int depth = binding.context ? -1 : 0;
        foreach (index, context : contexts) { if (context == binding.context) depth = (int)index + 1; }
        if (depth < 0) continue;
        if (binding.sequence.count > keys.count) { pending[i] = prefixes; continue; }
        uint position = exact_count++;
        while (position && (exact[position - 1].depth < (uint)depth ||
            (exact[position - 1].depth == (uint)depth && exact[position - 1].index < i)))
        {
            exact[position] = exact[position - 1]; position--;
        }
        exact[position] = {i, (uint)depth};
    }
    Candidates result;
    uint threshold = 0;
    bool blocked = false; bool selected = false;
    uint first = 0;
    action::Id[LIMIT] unbound; uint unbound_count = 0;
    foreach (rank : exact[:exact_count])
    {
        Binding* binding = &map.entries[rank.index];
        if (binding.kind == RuleKind.NO_ACTION)
        {
            if (!blocked || binding.source < threshold) threshold = binding.source;
            blocked = true; continue;
        }
        if (blocked && binding.source >= threshold) continue;
        if (binding.kind == RuleKind.UNBIND) { unbound[unbound_count++] = binding.action; continue; }
        bool suppressed = false;
        foreach (target : unbound[:unbound_count]) { if (target == binding.action) suppressed = true; }
        if (suppressed) continue;
        result.indices[result.count] = rank.index;
        result.storage[result.count++] = {repeat && !binding.repeatable ? (action::Id)0 : binding.action, binding.context, true};
        if (!selected) { first = rank.index; selected = true; }
    }
    // Upstream pending precedence is registration ordered, separate from exact
    // depth/source handling. Controls remove that complete sequence, even Unbind.
    for (uint i = 0; i < map.count; i++)
    {
        if (!pending[i]) continue;
        if (selected && first > i) { pending[i] = false; continue; }
        if (map.entries[i].kind == RuleKind.ACTION) continue;
        pending[i] = false;
        for (uint j = 0; j < i; j++)
        {
            if (pending[j] && map.entries[j].sequence.equals(map.entries[i].sequence)) pending[j] = false;
        }
    }
    foreach (value : pending[:map.count]) { if (value) result.pending = true; }
    return result;
}
fn Candidates? Keymap.candidates(&self, Sequence keys, Context[] contexts = {}, bool repeat = false)
{
    if (self.ordered) return ordered_candidates(self, keys, contexts, repeat, true);
    Prefix matched = self.prefix(keys, contexts, repeat)!;
    Candidates result = {.pending = matched.pending};
    if (matched.exact.consumed)
    {
        result.storage[0] = matched.exact; result.count = 1;
        for (uint i = 0; i < self.count; i++)
        {
            if (self.entries[i].sequence.equals(keys) && self.entries[i].context == matched.exact.context) { result.indices[0] = i; break; }
        }
    }
    return result;
}
