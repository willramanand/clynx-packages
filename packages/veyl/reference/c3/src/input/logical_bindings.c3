// Copied logical patterns and original received evidence. Native consumption is
// still decided by the tree/ticket protocol, never by a pattern's display label.
module input::bindings;
import input, input::keystroke, input::keyboard, platform;
alias ks = module input::keystroke;
alias kb = module input::keyboard;
struct LogicalStroke { ks::Name key; input::Modifiers modifiers; }
struct LogicalKeys { LogicalStroke[SEQUENCE_LIMIT] storage; uint count; }
struct Evidence { input::KeyText[SEQUENCE_LIMIT] text; input::KeyTicket[SEQUENCE_LIMIT] tickets; uint count; }
fn bool LogicalKeys.valid(&self)
{
    if (!self.count || self.count > SEQUENCE_LIMIT) return false;
    foreach (stroke : self.storage[:self.count])
    {
        ks::Keystroke logical = {.key = stroke.key, .modifiers = stroke.modifiers};
        if (!logical.valid()) return false;
    }
    return true;
}
fn bool LogicalKeys.same(&self, LogicalKeys* other)
{
    if (!other || !self.valid() || !other.valid() || self.count != other.count) return false;
    for (uint i = 0; i < self.count; i++)
    {
        if (self.storage[i].modifiers != other.storage[i].modifiers || self.storage[i].key.value()!! != other.storage[i].key.value()!!) return false;
    }
    return true;
}
fn LogicalKeys? logical_keys(String source, platform::OperatingSystem os)
{
    ks::Sequence parsed = ks::parse_sequence_with_os(source, os)!;
    LogicalKeys result = {.count = parsed.count};
    for (uint i = 0; i < parsed.count; i++)
    {
        if (parsed.storage[i].input.present) return INVALID_BINDING~;
        result.storage[i] = {parsed.storage[i].key, parsed.storage[i].modifiers};
    }
    return result;
}
fn input::Event evidence_event(Evidence* self, Sequence keys, uint index) @private
{
    return {.kind = input::Kind.KEY_DOWN, .key = keys.storage[index].key, .modifiers = keys.storage[index].modifiers,
        .key_text = self.text[index], .key_ticket = self.tickets[index]};
}
fn bool Evidence.valid(&self, Sequence keys)
{
    if (!keys.valid() || self.count != keys.count) return false;
    for (uint i = 0; i < self.count; i++)
    {
        input::Event event = evidence_event(self, keys, i);
        if (!event.valid() || event.key_text.mode == input::KeyTextMode.PREFER_CHARACTER || event.key_text.mode == input::KeyTextMode.REPLAY) return false;
    }
    return true;
}
fn void? Evidence.append(&self, input::Event event)
{
    if (self.count >= SEQUENCE_LIMIT || !event.valid() || event.kind != input::Kind.KEY_DOWN ||
        event.key_text.mode == input::KeyTextMode.PREFER_CHARACTER || event.key_text.mode == input::KeyTextMode.REPLAY) return INVALID_BINDING~;
    self.text[self.count] = event.key_text; self.tickets[self.count++] = event.key_ticket;
}
fn uint Binding.length(&self) => self.logical.count ? self.logical.count : self.sequence.count;
fn bool Binding.keys_valid(&self) => self.logical.count ? self.logical.valid() && !self.sequence.count : self.sequence.valid();
fn bool? binding_begins(Keymap* map, Binding* binding, Sequence keys, Evidence* evidence) @private
{
    if (binding.length() < keys.count) return false;
    if (!binding.logical.count) return begins(binding.sequence, keys);
    for (uint i = 0; i < keys.count; i++)
    {
        LogicalStroke stroke = binding.logical.storage[i];
        ks::Keystroke target = {.key = stroke.key, .modifiers = stroke.modifiers};
        input::Event received = {.kind = input::Kind.KEY_DOWN, .key = keys.storage[i].key, .modifiers = keys.storage[i].modifiers};
        if (evidence) received = evidence_event(evidence, keys, i);
        if (try matched = map.keyboard.matches(&target, received, binding.policy))
        {
            if (!matched) return false;
        }
        else { return false; }
    }
    return true;
}
fn bool mapped_equal(kb::Snapshot* layout, LogicalKeys* a, kb::Policy a_policy, LogicalKeys* c, kb::Policy c_policy) @private
{
    if (a.count != c.count) return false;
    for (uint i = 0; i < a.count; i++)
    {
        ks::Keystroke left = {.key = a.storage[i].key, .modifiers = a.storage[i].modifiers};
        ks::Keystroke right = {.key = c.storage[i].key, .modifiers = c.storage[i].modifiers};
        kb::Mapped x; kb::Mapped y;
        if (try mapped = layout.map(&left, a_policy)) { x = mapped; }
        else { return false; }
        if (try mapped = layout.map(&right, c_policy)) { y = mapped; }
        else { return false; }
        if (x.modifiers != y.modifiers || x.physical != y.physical || x.key.value()!! != y.key.value()!!) return false;
    }
    return true;
}
fn bool binding_keys_same(Keymap* map, Binding* a, Binding* c) @private
{
    if (!a.logical.count && !c.logical.count) return a.sequence.equals(c.sequence);
    if (!a.logical.count || !c.logical.count) return false;
    return mapped_equal(&map.keyboard, &a.logical, a.policy, &c.logical, c.policy);
}
fn bool rule_keys_same(NamedKeymap* map, ConditionalRule* a, ConditionalRule* c) @private
{
    if (!a.logical.count && !c.logical.count) return a.keys.equals(c.keys);
    if (!a.logical.count || !c.logical.count) return false;
    return mapped_equal(&map.keyboard, &a.logical, a.policy, &c.logical, c.policy);
}
fn bool? NamedKeymap.set_keyboard(&self, kb::Snapshot* snapshot)
{
    if (!self.valid()) return INVALID_MAP~;
    if (!snapshot || !snapshot.valid()) return kb::INVALID_LAYOUT~;
    if (self.has_keyboard && self.keyboard_enabled && self.keyboard.same(snapshot)!) return false;
    if (self.revision == ulong::max) return REVISION_EXHAUSTED~;
    self.keyboard = *snapshot; self.has_keyboard = true; self.keyboard_enabled = true; self.revision++; return true;
}
fn uint? NamedKeymap.add_logical_binding(&self, String source, BindingSpec spec, platform::OperatingSystem os,
    kb::Policy policy = kb::Policy.CURRENT_LAYOUT)
{
    if (!self.valid() || !self.has_keyboard) return INVALID_MAP~;
    LogicalKeys keys = logical_keys(source, os)!;
    if ((uint)policy > (uint)kb::Policy.US_EQUIVALENTS || !valid_rule(spec.kind, spec.action, spec.repeatable)) return INVALID_BINDING~;
    // Validate mapping now. Unknown logical characters stay logical; an explicit
    // equivalent whose selected slot has no required label rejects atomically.
    foreach (stroke : keys.storage[:keys.count])
    {
        ks::Keystroke target = {.key = stroke.key, .modifiers = stroke.modifiers};
        (void)self.keyboard.map(&target, policy)!;
    }
    ConditionalRule rule = {.logical = keys, .policy = policy, .action = spec.action, .repeatable = spec.repeatable,
        .layered = true, .unconditional = !spec.condition.len, .kind = spec.kind, .source = spec.source};
    if (spec.condition.len) { rule.predicate = input::context::parse_predicate(spec.condition)!; rule.conditional = true; }
    if (self.revision == ulong::max) return REVISION_EXHAUSTED~;
    if (self.count == LIMIT) return CAPACITY~;
    uint index = self.count; self.entries[self.count++] = rule; self.revision++; return index;
}

fn bool binding_pattern_begins(Keymap* map, Binding* full, Binding* prefix) @private
{
    if (full.length() < prefix.length()) return false;
    if (!full.logical.count && !prefix.logical.count) return begins(full.sequence, prefix.sequence);
    if (!full.logical.count || !prefix.logical.count) return false;
    LogicalKeys shortened = full.logical; shortened.count = prefix.logical.count;
    return mapped_equal(&map.keyboard, &shortened, full.policy, &prefix.logical, prefix.policy);
}
fn Binding rule_binding(ConditionalRule* rule) @private =>
    {.sequence = rule.keys, .logical = rule.logical, .policy = rule.policy};
struct BindingDisplay { kb::Mapped[SEQUENCE_LIMIT] storage; uint count; }
fn void? NamedKeymap.binding_display(&self, uint registration, BindingDisplay* output)
{
    if (!self.valid()) return INVALID_MAP~;
    if (!output || registration >= self.count) return INVALID_BINDING~;
    ConditionalRule* rule = &self.entries[registration];
    if (rule.logical.count && !self.keyboard_enabled) return kb::UNAVAILABLE~;
    BindingDisplay stage = {.count = rule.logical.count ? rule.logical.count : rule.keys.count};
    for (uint i = 0; i < stage.count; i++)
    {
        if (rule.logical.count)
        {
            ks::Keystroke target = {.key = rule.logical.storage[i].key, .modifiers = rule.logical.storage[i].modifiers};
            stage.storage[i] = self.keyboard.map(&target, rule.policy)!;
        }
        else
        {
            ks::Keystroke named = ks::from_named(rule.keys.storage[i])!;
            stage.storage[i] = {.key = named.key, .modifiers = named.modifiers, .display_key = named.key,
                .display_modifiers = named.modifiers, .native = rule.keys.storage[i], .has_native = true, .physical = true};
        }
    }
    *output = stage;
}
fn void? NamedKeymap.all_logical_bindings(&self, String source, platform::OperatingSystem os, BindingList* output,
    kb::Policy policy = kb::Policy.CURRENT_LAYOUT)
{
    if (!self.valid() || !self.has_keyboard) return INVALID_MAP~;
    if (!output || (uint)policy > (uint)kb::Policy.US_EQUIVALENTS) return INVALID_BINDING~;
    LogicalKeys keys = logical_keys(source, os)!;
    BindingList* stage = mem::new(BindingList); defer mem::free(stage); stage.map_revision = self.revision;
    for (uint i = self.count; i > 0; i--)
    {
        ConditionalRule* rule = &self.entries[i - 1];
        if (rule.logical.count && mapped_equal(&self.keyboard, &rule.logical, rule.policy, &keys, policy)) append_info(stage, self, i - 1)!;
    }
    *output = *stage;
}

// Failed native refresh must not keep matching logical keys against stale
// layout data. Preserve registrations for a later successful refresh.
fn bool? NamedKeymap.suspend_keyboard(&self)
{
    if (!self.valid()) return INVALID_MAP~;
    if (!self.keyboard_enabled) return false;
    if (self.revision == ulong::max) return REVISION_EXHAUSTED~;
    self.keyboard_enabled = false; self.revision++; return true;
}
