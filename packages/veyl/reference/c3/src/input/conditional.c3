// Original C3 condition-map adapter. Pinned context/keymap behavior references:
// docs/port-map.md. Large copied rule values stay in caller-owned storage.
module input::bindings;
import input::context, gpui::action, input::keyboard;
alias kc = module input::context;
struct ScopeFrame { Context numeric; kc::KeyContext named; bool has_named; }
struct ScopePath { ScopeFrame[CONTEXT_LIMIT] storage; uint count; }
struct ConditionalRule
{
    Sequence keys;
    Context numeric;
    kc::Predicate predicate;
    action::Id action;
    bool conditional, repeatable;
    bool layered, unconditional;
    RuleKind kind;
    uint source;
    LogicalKeys logical; keyboard::Policy policy;
}
struct NamedKeymap { ConditionalRule[LIMIT] entries; uint count; ulong revision; keyboard::Snapshot keyboard; bool has_keyboard, keyboard_enabled; TimeoutPolicy timeout_policy; }
struct ResolvedKeymap { Keymap map; ContextPath contexts; uint[LIMIT] registrations; }
// Empty condition is unconditional at deepest active depth. Source zero is the
// strongest/default source; larger indices have weaker disable precedence.
struct BindingSpec { action::Id action; String condition; RuleKind kind; uint source; bool repeatable; }
fn bool ScopePath.valid(&self)
{
    if (!self || self.count > CONTEXT_LIMIT) return false;
    foreach (&frame : self.storage[:self.count])
    {
        if (!frame.numeric && !frame.has_named) return false;
        if (!frame.named.valid() || (!frame.has_named && frame.named.count)) return false;
    }
    return true;
}
fn bool ScopePath.same(&self, ScopePath* other)
{
    if (!other || !self.valid() || !other.valid() || self.count != other.count) return false;
    for (uint i = 0; i < self.count; i++)
    {
        if (self.storage[i].numeric != other.storage[i].numeric || self.storage[i].has_named != other.storage[i].has_named ||
            !self.storage[i].named.same(&other.storage[i].named)) return false;
    }
    return true;
}
fn bool same_condition(ConditionalRule* left, ConditionalRule* right) @private =>
    left.conditional == right.conditional && left.unconditional == right.unconditional &&
    (left.conditional ? left.predicate.same(&right.predicate) : left.numeric == right.numeric);
fn bool NamedKeymap.valid(&self)
{
    if (!self || self.count > LIMIT || (uint)self.timeout_policy > (uint)TimeoutPolicy.NEEDED || (self.keyboard_enabled && !self.has_keyboard) || (self.has_keyboard && !self.keyboard.valid())) return false;
    foreach (index, &entry : self.entries[:self.count])
    {
        if ((entry.logical.count ? !entry.logical.valid() || entry.keys.count != 0 || !self.has_keyboard || !entry.layered ||
            (uint)entry.policy > (uint)keyboard::Policy.US_EQUIVALENTS : !entry.keys.valid()) || !valid_rule(entry.kind, entry.action, entry.repeatable)) return false;
        if (!entry.layered && (entry.kind != RuleKind.ACTION || entry.source || entry.unconditional)) return false;
        if (entry.unconditional && (entry.conditional || entry.numeric)) return false;
        if (entry.conditional)
        {
            if (entry.numeric || !entry.predicate.valid()) return false;
        }
        else if (entry.predicate.count) { return false; }
        for (sz j = 0; j < index; j++)
        {
            if (!entry.layered && !self.entries[j].layered && entry.keys.equals(self.entries[j].keys) && same_condition(entry, &self.entries[j])) return false;
        }
    }
    return true;
}
fn bool NamedKeymap.same(&self, NamedKeymap* other)
{
    if (!other || !self.valid() || !other.valid() || self.revision != other.revision || self.count != other.count || self.has_keyboard != other.has_keyboard || self.keyboard_enabled != other.keyboard_enabled || self.timeout_policy != other.timeout_policy) return false;
    if (self.has_keyboard && !self.keyboard.same(&other.keyboard)!!) return false;
    for (uint i = 0; i < self.count; i++)
    {
        ConditionalRule* left = &self.entries[i]; ConditionalRule* right = &other.entries[i];
        if (left.logical.count != right.logical.count || left.policy != right.policy ||
            (left.logical.count ? !left.logical.same(&right.logical) : !left.keys.equals(right.keys)) || left.action != right.action || left.repeatable != right.repeatable ||
            left.layered != right.layered || left.kind != right.kind || left.source != right.source ||
            !same_condition(left, right)) return false;
    }
    return true;
}
fn bool? register_rule(NamedKeymap* map, Stroke[] keys, action::Id action, Context numeric, kc::Predicate* predicate, bool repeatable) @private
{
    if (!map.valid()) return INVALID_MAP~;
    Sequence parsed = sequence(keys)!;
    if (!action || (predicate && !predicate.valid())) return INVALID_BINDING~;
    ConditionalRule rule = {.keys = parsed, .numeric = numeric, .action = action, .conditional = predicate != null, .repeatable = repeatable};
    if (predicate) rule.predicate = *predicate;
    uint index = map.count;
    for (uint i = 0; i < map.count; i++)
    {
        if (!map.entries[i].layered && map.entries[i].keys.equals(parsed) && same_condition(&map.entries[i], &rule)) { index = i; break; }
    }
    if (index < map.count && map.entries[index].action == action && map.entries[index].repeatable == repeatable) return false;
    if (map.revision == ulong::max) return REVISION_EXHAUSTED~;
    if (index == LIMIT) return CAPACITY~;
    // Replacement becomes the latest registration, including same-depth ties
    // against a different condition that currently matches the same sequence.
    if (index < map.count)
    {
        for (uint i = index + 1; i < map.count; i++) map.entries[i - 1] = map.entries[i];
    }
    else { map.count++; }
    map.entries[map.count - 1] = rule; map.revision++; return true;
}
fn bool? NamedKeymap.bind_sequence(&self, Stroke[] keys, action::Id action, Context numeric = (Context)0, bool repeatable = false) =>
    register_rule(self, keys, action, numeric, null, repeatable);
fn bool? NamedKeymap.bind(&self, Stroke key, action::Id action, Context numeric = (Context)0, bool repeatable = false)
{
    Stroke[1] keys = {key}; return self.bind_sequence(keys[..], action, numeric, repeatable);
}
fn bool? NamedKeymap.bind_sequence_when(&self, Stroke[] keys, action::Id action, String condition, bool repeatable = false)
{
    kc::Predicate predicate = kc::parse_predicate(condition)!;
    return register_rule(self, keys, action, (Context)0, &predicate, repeatable);
}
fn bool? NamedKeymap.bind_when(&self, Stroke key, action::Id action, String condition, bool repeatable = false)
{
    Stroke[1] keys = {key}; return self.bind_sequence_when(keys[..], action, condition, repeatable);
}
fn bool? unregister_rule(NamedKeymap* map, Stroke[] keys, Context numeric, kc::Predicate* predicate) @private
{
    if (!map.valid()) return INVALID_MAP~;
    Sequence parsed = sequence(keys)!;
    ConditionalRule rule = {.numeric = numeric, .conditional = predicate != null};
    if (predicate) rule.predicate = *predicate;
    for (uint i = 0; i < map.count; i++)
    {
        if (map.entries[i].layered || !map.entries[i].keys.equals(parsed) || !same_condition(&map.entries[i], &rule)) continue;
        if (map.revision == ulong::max) return REVISION_EXHAUSTED~;
        for (uint j = i + 1; j < map.count; j++) map.entries[j - 1] = map.entries[j];
        map.entries[--map.count] = {}; map.revision++; return true;
    }
    return false;
}
fn bool? NamedKeymap.unbind_sequence(&self, Stroke[] keys, Context numeric = (Context)0) => unregister_rule(self, keys, numeric, null);
fn bool? NamedKeymap.unbind_sequence_when(&self, Stroke[] keys, String condition)
{
    kc::Predicate predicate = kc::parse_predicate(condition)!; return unregister_rule(self, keys, (Context)0, &predicate);
}
fn bool? NamedKeymap.unbind(&self, Stroke key, Context numeric = (Context)0)
{
    Stroke[1] keys = {key}; return self.unbind_sequence(keys[..], numeric);
}
fn bool? NamedKeymap.unbind_when(&self, Stroke key, String condition)
{
    Stroke[1] keys = {key}; return self.unbind_sequence_when(keys[..], condition);
}
fn bool? NamedKeymap.clear(&self)
{
    if (!self.valid()) return INVALID_MAP~;
    if (!self.count) return false;
    if (self.revision == ulong::max) return REVISION_EXHAUSTED~;
    self.count = 0; self.revision++; return true;
}
fn uint? NamedKeymap.add_binding(&self, Stroke[] keys, BindingSpec spec)
{
    if (!self.valid()) return INVALID_MAP~;
    Sequence parsed = sequence(keys)!;
    if (!valid_rule(spec.kind, spec.action, spec.repeatable)) return INVALID_BINDING~;
    ConditionalRule rule = {.keys = parsed, .action = spec.action, .repeatable = spec.repeatable,
        .layered = true, .unconditional = !spec.condition.len, .kind = spec.kind, .source = spec.source};
    if (spec.condition.len) { rule.predicate = kc::parse_predicate(spec.condition)!; rule.conditional = true; }
    if (self.revision == ulong::max) return REVISION_EXHAUSTED~;
    if (self.count == LIMIT) return CAPACITY~;
    uint index = self.count; self.entries[self.count++] = rule; self.revision++; return index;
}
fn void? NamedKeymap.remove_at(&self, uint index)
{
    if (!self.valid()) return INVALID_MAP~;
    if (index >= self.count) return INVALID_BINDING~;
    if (self.revision == ulong::max) return REVISION_EXHAUSTED~;
    for (uint i = index + 1; i < self.count; i++) self.entries[i - 1] = self.entries[i];
    self.entries[--self.count] = {}; self.revision++;
}
struct ResolveScratch @private { kc::KeyContext[CONTEXT_LIMIT] contexts; ResolvedKeymap output; }
fn void? NamedKeymap.resolve(&self, ScopePath* scopes, ResolvedKeymap* output)
{
    if (!self.valid()) return INVALID_MAP~;
    if (!output || !scopes || !scopes.valid()) return INVALID_BINDING~;
    ResolveScratch* stage = mem::new(ResolveScratch); defer mem::free(stage);
    stage.output.map.timeout_policy = self.timeout_policy;
    stage.output.map.has_keyboard = self.has_keyboard;
    if (self.has_keyboard) stage.output.map.keyboard = self.keyboard;
    foreach (rule : self.entries[:self.count]) { if (rule.layered) stage.output.map.ordered = true; }
    stage.output.contexts.count = scopes.count;
    for (uint i = 0; i < scopes.count; i++)
    {
        stage.contexts[i] = scopes.storage[i].named;
        stage.output.contexts.storage[i] = (Context)(i + 1);
    }
    foreach (registration, &rule : self.entries[:self.count])
    {
        if (rule.logical.count && !self.keyboard_enabled) continue;
        uint depth = 0;
        if (rule.conditional)
        {
            kc::Depth matched = rule.predicate.depth_of(stage.contexts[:scopes.count])!;
            if (!matched.matched) continue;
            depth = matched.depth;
        }
        else if (rule.unconditional) { depth = scopes.count; }
        else if (rule.numeric)
        {
            for (uint i = 0; i < scopes.count; i++) { if (scopes.storage[i].numeric == rule.numeric) depth = i + 1; }
            if (!depth) continue;
        }
        if (stage.output.map.ordered)
        {
            stage.output.registrations[stage.output.map.count] = (uint)registration;
            stage.output.map.entries[stage.output.map.count++] = {.sequence = rule.keys, .action = rule.action, .context = (Context)depth,
                .repeatable = rule.repeatable, .kind = rule.kind, .source = rule.source, .logical = rule.logical, .policy = rule.policy};
        }
        else
        {
            (void)stage.output.map.bind_sequence(rule.keys.storage[:rule.keys.count], rule.action, (Context)depth, rule.repeatable)!;
            for (uint i = 0; i < stage.output.map.count; i++)
            {
                if (stage.output.map.entries[i].context == (Context)depth && stage.output.map.entries[i].sequence.equals(rule.keys))
                {
                    stage.output.registrations[i] = (uint)registration;
                }
            }
        }
    }
    stage.output.map.revision = self.revision;
    *output = stage.output;
}

fn bool? NamedKeymap.set_timeout_policy(&self, TimeoutPolicy policy)
{
    if (!self.valid()) return INVALID_MAP~;
    if ((uint)policy > (uint)TimeoutPolicy.NEEDED) return INVALID_BINDING~;
    if (self.timeout_policy == policy) return false;
    if (self.revision == ulong::max) return REVISION_EXHAUSTED~;
    self.timeout_policy = policy; self.revision++; return true;
}
