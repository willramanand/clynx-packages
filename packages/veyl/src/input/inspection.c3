// Original C3 binding-inspection adaptation. Pinned keymap/context/dispatch
// references and deliberately separate static/runtime policies: docs/port-map.md.
module input::bindings;
import gpui::action;
struct BindingInfo { ConditionalRule rule; uint registration, depth; bool has_depth; }
struct BindingList { BindingInfo[LIMIT] storage; uint count; ulong map_revision; }
fn bool? covers_condition(ConditionalRule* control, ConditionalRule* binding) @private
{
    // No predicate or numeric restriction covers every context, regardless of
    // whether that rule uses legacy global or deepest unconditional dispatch.
    if (!control.conditional && !control.numeric) return true;
    if (!binding.conditional && !binding.numeric) return false;
    if (control.numeric) return !binding.conditional && control.numeric == binding.numeric;
    if (!binding.conditional) return false;
    return control.predicate.is_superset(&binding.predicate);
}
fn void? append_info(BindingList* list, NamedKeymap* map, uint registration, uint depth = 0, bool has_depth = false, bool sorted = false) @private
{
    if (list.count == LIMIT || registration >= map.count) return CAPACITY~;
    uint index = list.count++;
    if (sorted)
    {
        while (index && (list.storage[index - 1].depth < depth ||
            (list.storage[index - 1].depth == depth && list.storage[index - 1].registration < registration)))
        {
            list.storage[index] = list.storage[index - 1]; index--;
        }
    }
    list.storage[index] = {.rule = map.entries[registration], .registration = registration, .depth = depth, .has_depth = has_depth};
}
fn void? NamedKeymap.all_bindings_for_input(&self, Stroke[] keys, BindingList* output)
{
    if (!output) return INVALID_BINDING~;
    if (!self.valid()) return INVALID_MAP~;
    Sequence parsed = sequence(keys)!;
    BindingList* result = mem::new(BindingList); defer mem::free(result);
    Keymap* keymap = mem::new(Keymap); defer mem::free(keymap); keymap.keyboard = self.keyboard;
    result.map_revision = self.revision;
    for (uint i = self.count; i > 0; i--)
    {
        Binding binding = rule_binding(&self.entries[i - 1]);
        if (binding.length() == parsed.count && binding_begins(keymap, &binding, parsed, null)!) append_info(result, self, i - 1)!;
    }
    *output = *result;
}
fn void? NamedKeymap.bindings_for_action(&self, action::Id action, BindingList* output)
{
    if (!output || !action) return INVALID_BINDING~;
    if (!self.valid()) return INVALID_MAP~;
    BindingList* result = mem::new(BindingList); defer mem::free(result);
    result.map_revision = self.revision;
    for (uint i = 0; i < self.count; i++)
    {
        ConditionalRule* binding = &self.entries[i];
        if (binding.kind != RuleKind.ACTION || binding.action != action) continue;
        bool hidden = false;
        for (uint j = i + 1; j < self.count; j++)
        {
            ConditionalRule* control = &self.entries[j];
            if (control.kind == RuleKind.ACTION || !rule_keys_same(self, control, binding)) continue;
            if (control.kind == RuleKind.UNBIND && control.action != action) continue;
            if (covers_condition(control, binding)!) { hidden = true; break; }
        }
        if (!hidden) append_info(result, self, i)!;
    }
    *output = *result;
}
struct InspectionScratch @private { ResolvedKeymap resolved; BindingList result; }
fn void? NamedKeymap.bindings_for_action_in(&self, action::Id action, ScopePath* scopes, BindingList* output)
{
    if (!output || !action) return INVALID_BINDING~;
    BindingList* visible = mem::new(BindingList); defer mem::free(visible);
    self.bindings_for_action(action, visible)!;
    InspectionScratch* stage = mem::new(InspectionScratch); defer mem::free(stage);
    self.resolve(scopes, &stage.resolved)!;
    stage.result.map_revision = self.revision;
    foreach (&info : visible.storage[:visible.count])
    {
        for (uint i = 0; i < stage.resolved.map.count; i++)
        {
            if (stage.resolved.registrations[i] != info.registration) continue;
            Candidates matches = stage.resolved.map.pattern_candidates(i,
                stage.resolved.contexts.storage[:stage.resolved.contexts.count])!;
            if (matches.count && matches.storage[0].action == action)
            {
                append_info(&stage.result, self, info.registration, (uint)stage.resolved.map.entries[i].context, true)!;
            }
            break;
        }
    }
    *output = stage.result;
}
fn bool? NamedKeymap.highest_binding_for_action_in(&self, action::Id action, ScopePath* scopes, BindingInfo* output)
{
    if (!output) return INVALID_BINDING~;
    BindingList* result = mem::new(BindingList); defer mem::free(result);
    self.bindings_for_action_in(action, scopes, result)!;
    if (!result.count) return false;
    *output = result.storage[result.count - 1]; return true;
}
fn void? NamedKeymap.possible_next(&self, Stroke[] prefix, ScopePath* scopes, BindingList* output)
{
    if (!output || prefix.len > SEQUENCE_LIMIT) return INVALID_BINDING~;
    Sequence typed = {.count = (uint)prefix.len};
    foreach (index, stroke : prefix)
    {
        if (!stroke.valid()) return INVALID_BINDING~;
        typed.storage[index] = stroke;
    }
    InspectionScratch* stage = mem::new(InspectionScratch); defer mem::free(stage);
    self.resolve(scopes, &stage.resolved)!;
    stage.result.map_revision = self.revision;
    for (uint i = 0; i < stage.resolved.map.count; i++)
    {
        Binding* binding = &stage.resolved.map.entries[i];
        if (binding.kind != RuleKind.ACTION || binding.length() <= typed.count || !binding_begins(&stage.resolved.map, binding, typed, null)!) continue;
        Candidates matches = stage.resolved.map.pattern_candidates(i, stage.resolved.contexts.storage[:stage.resolved.contexts.count])!;
        bool survives = false;
        foreach (index : matches.indices[:matches.count]) { if (index == i) survives = true; }
        if (survives) append_info(&stage.result, self, stage.resolved.registrations[i], (uint)binding.context, true, true)!;
    }
    *output = stage.result;
}
