// Original bounded value key map. No callbacks, borrowed strings or native state.
module input::bindings;
import input, gpui::action;
excuse { INVALID_MAP, INVALID_BINDING, CAPACITY, REVISION_EXHAUSTED }
const LIMIT = 64;
const CONTEXT_LIMIT = 16;
typedef Context = ulong;
struct Stroke { input::Key key; input::Modifiers modifiers; }
fn bool Stroke.valid(self) => input::known_key(self.key) && self.key != input::Key.NONE && input::valid_modifiers(self.modifiers);
fn bool Stroke.equals(self, Stroke other) => self.key == other.key && self.modifiers == other.modifiers;
struct Binding { Stroke stroke; Context context; action::Id action; bool repeatable; }
struct Keymap { Binding[LIMIT] entries; uint count; ulong revision; }
struct ContextPath { Context[CONTEXT_LIMIT] storage; uint count; }
struct Match { action::Id action; Context context; bool consumed; }
fn bool Keymap.valid(&self)
{
    if (!self || self.count > LIMIT) return false;
    for (uint i = 0; i < self.count; i++)
    {
        Binding binding = self.entries[i];
        if (!binding.stroke.valid() || !binding.action) return false;
        for (uint j = 0; j < i; j++)
        {
            if (self.entries[j].context == binding.context && self.entries[j].stroke.equals(binding.stroke)) return false;
        }
    }
    return true;
}
fn bool? Keymap.bind(&self, Stroke stroke, action::Id command, Context context = (Context)0, bool repeatable = false)
{
    if (!self.valid()) return INVALID_MAP~;
    if (!stroke.valid() || !command) return INVALID_BINDING~;
    uint index = self.count;
    for (uint i = 0; i < self.count; i++)
    {
        if (self.entries[i].context == context && self.entries[i].stroke.equals(stroke)) { index = i; break; }
    }
    if (index < self.count && self.entries[index].action == command && self.entries[index].repeatable == repeatable) return false;
    if (self.revision == ulong::max) return REVISION_EXHAUSTED~;
    if (index == LIMIT) return CAPACITY~;
    self.entries[index] = {stroke, context, command, repeatable};
    if (index == self.count) self.count++;
    self.revision++;
    return true;
}
fn bool? Keymap.unbind(&self, Stroke stroke, Context context = (Context)0)
{
    if (!self.valid()) return INVALID_MAP~;
    if (!stroke.valid()) return INVALID_BINDING~;
    for (uint i = 0; i < self.count; i++)
    {
        if (self.entries[i].context != context || !self.entries[i].stroke.equals(stroke)) continue;
        if (self.revision == ulong::max) return REVISION_EXHAUSTED~;
        for (uint j = i + 1; j < self.count; j++) self.entries[j - 1] = self.entries[j];
        self.entries[--self.count] = {}; self.revision++; return true;
    }
    return false;
}
fn bool? Keymap.clear(&self)
{
    if (!self.valid()) return INVALID_MAP~;
    if (!self.count) return false;
    if (self.revision == ulong::max) return REVISION_EXHAUSTED~;
    self.count = 0; self.revision++; return true;
}
fn Match? Keymap.match(&self, Stroke stroke, Context[] contexts = {}, bool repeat = false)
{
    if (!self.valid()) return INVALID_MAP~;
    if (!stroke.valid() || contexts.len > CONTEXT_LIMIT) return INVALID_BINDING~;
    foreach (context : contexts) if (!context) return INVALID_BINDING~;
    Match result;
    int selected = -1;
    foreach (binding : self.entries[:self.count])
    {
        if (!binding.stroke.equals(stroke)) continue;
        int depth = binding.context ? -1 : 0;
        foreach (index, context : contexts) if (context == binding.context) depth = (int)index + 1;
        if (depth < 0 || depth <= selected) continue;
        selected = depth;
        result = {repeat && !binding.repeatable ? (action::Id)0 : binding.action, binding.context, true};
    }
    return result;
}
