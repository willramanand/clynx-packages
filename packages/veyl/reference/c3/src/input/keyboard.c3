// Original C3 adaptation of selected GPUI Windows keyboard mapping behavior.
// Reference: Zed f0d896f2c18a543335eb155f729d36b624695591,
// crates/gpui_windows/src/keyboard.rs. Copied values; no native layout handles.
module input::keyboard;
import input, input::keystroke, input::bindings, platform, std::core::mem;
alias ks = module input::keystroke;
alias b = module input::bindings;
excuse { INVALID_LAYOUT, INVALID_MAPPING, UNAVAILABLE, PLATFORM_FAILED }
const LIMIT = 64;
enum Policy : uint { CURRENT_LAYOUT, US_EQUIVALENTS }
struct Entry { input::Key key; ks::Name plain, shifted; bool plain_dead, shifted_dead; }
struct Snapshot { platform::OperatingSystem os; ks::Name id; Entry[LIMIT] storage; uint count; }
struct Mapped
{
    ks::Name key; input::Modifiers modifiers;
    ks::Name display_key; input::Modifiers display_modifiers;
    b::Stroke native; bool has_native, physical;
}
fn bool candidate(input::Key key) => (key >= input::Key.DIGIT_0 && key <= input::Key.DIGIT_9) ||
    (key >= input::Key.OEM_1 && key <= input::Key.OEM_102) || key == input::Key.ABNT_C1;
fn bool same_name(ks::Name* a, ks::Name* c) @private
{
    if (a.length != c.length) return false;
    for (uint i = 0; i < a.length; i++) { if (a.storage[i] != c.storage[i]) return false; }
    return true;
}
fn ks::Name? label(String value)
{
    if (value.len > ks::KEY_LIMIT) return INVALID_LAYOUT~;
    ks::Name result = {.length = (uint)value.len};
    foreach (index, byte : value) result.storage[index] = byte;
    if (!result.valid()) return INVALID_LAYOUT~;
    return result;
}
fn bool Entry.valid(&self) => candidate(self.key) && (!self.plain.length || self.plain.valid()) &&
    (!self.shifted.length || self.shifted.valid()) && (!self.plain_dead || self.plain.length != 0) &&
    (!self.shifted_dead || self.shifted.length != 0);
fn bool Snapshot.valid(&self)
{
    if (self.os != platform::OperatingSystem.WINDOWS || !self.id.valid() || self.count > LIMIT) return false;
    for (uint i = 0; i < self.count; i++)
    {
        if (!self.storage[i].valid()) return false;
        for (uint j = 0; j < i; j++) { if (self.storage[i].key == self.storage[j].key) return false; }
    }
    return true;
}
fn void? snapshot(String id, Entry[] entries, Snapshot* output)
{
    if (!output || entries.len > LIMIT) return INVALID_LAYOUT~;
    Snapshot* stage = mem::new(Snapshot); defer mem::free(stage);
    stage.os = platform::OperatingSystem.WINDOWS; stage.id = label(id)!; stage.count = (uint)entries.len;
    foreach (index, entry : entries) stage.storage[index] = entry;
    if (!stage.valid()) return INVALID_LAYOUT~;
    *output = *stage;
}
fn bool? Snapshot.same(&self, Snapshot* other)
{
    if (!other || !self.valid() || !other.valid()) return INVALID_LAYOUT~;
    if (self.os != other.os || self.count != other.count || !same_name(&self.id, &other.id)) return false;
    for (uint i = 0; i < self.count; i++)
    {
        Entry* a = &self.storage[i]; Entry* c = &other.storage[i];
        if (a.key != c.key || a.plain_dead != c.plain_dead || a.shifted_dead != c.shifted_dead ||
            !same_name(&a.plain, &c.plain) || !same_name(&a.shifted, &c.shifted)) return false;
    }
    return true;
}
struct UsKey @private { input::Key key; String plain, shifted; }
const UsKey[] US_KEYS = {
    {input::Key.OEM_3,"`","~"}, {input::Key.OEM_MINUS,"-","_"}, {input::Key.OEM_PLUS,"=","+"},
    {input::Key.OEM_4,"[","{"}, {input::Key.OEM_5,"\\","|"}, {input::Key.OEM_6,"]","}"},
    {input::Key.OEM_1,";",":"}, {input::Key.OEM_7,"'","\""}, {input::Key.OEM_COMMA,",","<"},
    {input::Key.OEM_PERIOD,".",">"}, {input::Key.OEM_2,"/","?"},
    {input::Key.DIGIT_0,"0",")"}, {input::Key.DIGIT_1,"1","!"}, {input::Key.DIGIT_2,"2","@"},
    {input::Key.DIGIT_3,"3","#"}, {input::Key.DIGIT_4,"4","$"}, {input::Key.DIGIT_5,"5","%"},
    {input::Key.DIGIT_6,"6","^"}, {input::Key.DIGIT_7,"7","&"}, {input::Key.DIGIT_8,"8","*"},
    {input::Key.DIGIT_9,"9","("}
};
fn Mapped? Snapshot.map(&self, ks::Keystroke* target, Policy policy = Policy.CURRENT_LAYOUT)
{
    if (!self.valid() || !target || !target.valid() || target.input.present || (uint)policy > (uint)Policy.US_EQUIVALENTS) return INVALID_MAPPING~;
    Mapped result = {.key = target.key, .modifiers = target.modifiers, .display_key = target.key, .display_modifiers = target.modifiers};
    input::Key selected = input::Key.NONE; bool shifted = false;
    String key = target.key.value()!;
    if (policy == Policy.US_EQUIVALENTS)
    {
        foreach (entry : US_KEYS)
        {
            if (key == entry.plain || key == entry.shifted) { selected = entry.key; shifted = key == entry.shifted; break; }
        }
    }
    else
    {
        // Same collision precedence as the pinned mapper: later candidates win,
        // with the shifted label registered after the plain label of each slot.
        foreach (&entry : self.storage[:self.count])
        {
            if (entry.plain.length && same_name(&target.key, &entry.plain)) { selected = entry.key; shifted = false; }
            if (entry.shifted.length && same_name(&target.key, &entry.shifted)) { selected = entry.key; shifted = true; }
        }
    }
    if (selected != input::Key.NONE)
    {
        foreach (&entry : self.storage[:self.count])
        {
            if (entry.key != selected) continue;
            shifted = shifted || (bool)(target.modifiers & input::SHIFT);
            if (!entry.plain.length || (shifted && !entry.shifted.length)) return INVALID_MAPPING~;
            result.key = shifted ? entry.shifted : entry.plain; result.modifiers &= ~input::SHIFT;
            result.display_key = entry.plain; result.display_modifiers = result.modifiers | (shifted ? input::SHIFT : (input::Modifiers)0);
            result.native = {selected, result.display_modifiers}; result.has_native = true;
            return result;
        }
        return INVALID_MAPPING~;
    }
    if (try named = target.to_named())
    {
        // Digits are layout-sensitive too. A missing label must not silently
        // turn a logical digit into its US virtual-key position.
        if (candidate(named.key) && key.len == 1) return result;
        result.native = named; result.has_native = true; result.physical = candidate(named.key);
    }
    return result;
}
// Pure matching evidence only. The tree must separately validate committed
// focus/context, pending snapshots and native key ownership before consumption.
fn bool? Snapshot.matches(&self, ks::Keystroke* target, input::Event event, Policy policy = Policy.CURRENT_LAYOUT)
{
    Mapped mapped = self.map(target, policy)!;
    if (!event.valid()) return INVALID_MAPPING~;
    if (event.kind != input::Kind.KEY_DOWN || event.key_text.mode == input::KeyTextMode.PREFER_CHARACTER ||
        event.key_text.mode == input::KeyTextMode.REPLAY) return false;
    if (mapped.physical) return mapped.native.key == event.key && mapped.native.modifiers == event.modifiers;
    ks::Keystroke named = ks::from_named({event.key, event.modifiers})!;
    ks::Name primary = named.key; input::Modifiers modifiers = event.modifiers;
    if (candidate(event.key))
    {
        bool found = false;
        foreach (&entry : self.storage[:self.count])
        {
            if (entry.key != event.key) continue;
            ks::Name selected = (modifiers & input::SHIFT) ? entry.shifted : entry.plain;
            if (selected.length) { primary = selected; modifiers &= ~input::SHIFT; found = true; }
            break;
        }
        if (!found) return false;
    }
    if (same_name(&mapped.key, &primary) && mapped.modifiers == modifiers) return true;
    return !mapped.modifiers && event.key_text.mode == input::KeyTextMode.PREVIEW && event.key_text.length &&
        event.key_text.value()! != primary.value()! && event.key_text.value()! == mapped.key.value()!;
}
fn void? capture(Snapshot* output)
{
    if (!output) return INVALID_LAYOUT~;
    Snapshot* stage = mem::new(Snapshot); defer mem::free(stage);
    backend::capture(stage)!;
    if (!stage.valid()) return INVALID_LAYOUT~;
    *output = *stage;
}
// KeybindingKeystroke::new_with_mapper (keystroke.rs:321-328): null mapper is the
// pinned DummyKeyboardMapper (display = inner); key equivalents select US_EQUIVALENTS.
fn ks::KeybindingKeystroke? new_with_mapper(ks::Keystroke inner, bool use_key_equivalents, Snapshot* mapper)
{
    if (!mapper) return ks::from_keystroke(inner);
    Mapped mapped = mapper.map(&inner, use_key_equivalents ? Policy.US_EQUIVALENTS : Policy.CURRENT_LAYOUT)!;
    ks::Keystroke mapped_inner = {.modifiers = mapped.modifiers, .key = mapped.key, .input = inner.input};
    return ks::new_keybinding(mapped_inner, mapped.display_modifiers, mapped.display_key.value()!);
}
