// Original bounded value key map. No callbacks, borrowed strings or native state.
module input::bindings;
import input, gpui::action, input::keyboard;
excuse { INVALID_MAP, INVALID_BINDING, CAPACITY, REVISION_EXHAUSTED }
const LIMIT = 64;
const CONTEXT_LIMIT = 16;
const SEQUENCE_LIMIT = 4;
typedef Context = ulong;
struct Stroke { input::Key key; input::Modifiers modifiers; }
fn bool Stroke.valid(self) => input::known_key(self.key) && self.key != input::Key.NONE && input::valid_modifiers(self.modifiers);
fn bool Stroke.equals(self, Stroke other) => self.key == other.key && self.modifiers == other.modifiers;
struct Sequence { Stroke[SEQUENCE_LIMIT] storage; uint count; }
fn bool Sequence.valid(self)
{
    if (!self.count || self.count > SEQUENCE_LIMIT) return false;
    foreach (stroke : self.storage[:self.count]) { if (!stroke.valid()) return false; }
    return true;
}
fn bool Sequence.equals(self, Sequence other)
{
    if (!self.valid() || !other.valid() || self.count != other.count) return false;
    for (uint i = 0; i < self.count; i++) { if (!self.storage[i].equals(other.storage[i])) return false; }
    return true;
}
fn Sequence? sequence(Stroke[] strokes)
{
    if (!strokes.len || strokes.len > SEQUENCE_LIMIT) return INVALID_BINDING~;
    Sequence result = {.count = (uint)strokes.len};
    foreach (index, stroke : strokes)
    {
        if (!stroke.valid()) return INVALID_BINDING~;
        result.storage[index] = stroke;
    }
    return result;
}
enum TimeoutPolicy : uint { ALWAYS, NEEDED }
enum RuleKind : uint { ACTION, NO_ACTION, UNBIND }
struct Binding { Sequence sequence; Context context; action::Id action; bool repeatable; RuleKind kind; uint source; LogicalKeys logical; keyboard::Policy policy; }
struct Keymap { Binding[LIMIT] entries; uint count; ulong revision; bool ordered; input::keyboard::Snapshot keyboard; bool has_keyboard; TimeoutPolicy timeout_policy; }
struct ContextPath { Context[CONTEXT_LIMIT] storage; uint count; }
struct Match { action::Id action; Context context; bool consumed; }
struct Prefix { Match exact; Context context; bool consumed, pending; }
fn bool Keymap.valid(&self)
{
    if (!self || self.count > LIMIT || (uint)self.timeout_policy > (uint)TimeoutPolicy.NEEDED || (self.has_keyboard && !self.keyboard.valid())) return false;
    for (uint i = 0; i < self.count; i++)
    {
        Binding binding = self.entries[i];
        if (!binding.keys_valid() || (binding.logical.count && (!self.has_keyboard || !self.ordered || (uint)binding.policy > (uint)keyboard::Policy.US_EQUIVALENTS)) || !valid_rule(binding.kind, binding.action, binding.repeatable)) return false;
        if (!self.ordered && (binding.kind != RuleKind.ACTION || binding.source)) return false;
        for (uint j = 0; j < i; j++)
        {
            if (!self.ordered && self.entries[j].context == binding.context && self.entries[j].sequence.equals(binding.sequence)) return false;
        }
    }
    return true;
}
fn bool? Keymap.bind(&self, Stroke stroke, action::Id command, Context context = (Context)0, bool repeatable = false)
{
    Stroke[1] strokes = {stroke};
    return self.bind_sequence(strokes[..], command, context, repeatable);
}
fn bool? Keymap.bind_sequence(&self, Stroke[] strokes, action::Id command, Context context = (Context)0, bool repeatable = false)
{
    if (!self.valid()) return INVALID_MAP~;
    if (self.ordered) return INVALID_MAP~;
    Sequence keys = sequence(strokes)!;
    if (!command) return INVALID_BINDING~;
    uint index = self.count;
    for (uint i = 0; i < self.count; i++)
    {
        if (self.entries[i].context == context && self.entries[i].sequence.equals(keys)) { index = i; break; }
    }
    if (index < self.count && self.entries[index].action == command && self.entries[index].repeatable == repeatable) return false;
    if (self.revision == ulong::max) return REVISION_EXHAUSTED~;
    if (index == LIMIT) return CAPACITY~;
    self.entries[index] = {.sequence = keys, .context = context, .action = command, .repeatable = repeatable};
    if (index == self.count) self.count++;
    self.revision++;
    return true;
}
fn bool? Keymap.unbind(&self, Stroke stroke, Context context = (Context)0)
{
    Stroke[1] strokes = {stroke};
    return self.unbind_sequence(strokes[..], context);
}
fn bool? Keymap.unbind_sequence(&self, Stroke[] strokes, Context context = (Context)0)
{
    if (!self.valid()) return INVALID_MAP~;
    if (self.ordered) return INVALID_MAP~;
    Sequence keys = sequence(strokes)!;
    for (uint i = 0; i < self.count; i++)
    {
        if (self.entries[i].context != context || !self.entries[i].sequence.equals(keys)) continue;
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
    Stroke[1] strokes = {stroke};
    return self.match_sequence(sequence(strokes[..])!, contexts, repeat);
}
fn bool valid_contexts(Context[] contexts) @private
{
    if (contexts.len > CONTEXT_LIMIT) return false;
    foreach (context : contexts) { if (!context) return false; }
    return true;
}
fn Prefix? lookup(Keymap* self, Sequence keys, Context[] contexts, bool repeat, bool prefixes, bool pinned = false, Context scope = (Context)0, Evidence* evidence = null) @private
{
    if (!self.valid()) return INVALID_MAP~;
    if (!keys.valid() || !valid_contexts(contexts) || (evidence && !evidence.valid(keys))) return INVALID_BINDING~;
    if (self.ordered)
    {
        Candidates candidates = ordered_candidates(self, keys, contexts, repeat, prefixes, pinned, scope, evidence)!;
        Prefix result = {.pending = candidates.pending, .consumed = candidates.count != 0 || candidates.pending};
        if (candidates.count) { result.exact = candidates.storage[0]; result.context = result.exact.context; }
        return result;
    }
    Prefix result;
    int selected = -1;
    foreach (binding : self.entries[:self.count])
    {
        if (pinned && binding.context != scope) continue;
        if (binding.sequence.count < keys.count || (!prefixes && binding.sequence.count != keys.count)) continue;
        bool matches = true;
        for (uint i = 0; i < keys.count; i++)
        {
            if (!binding.sequence.storage[i].equals(keys.storage[i])) { matches = false; break; }
        }
        if (!matches) continue;
        int depth = binding.context ? -1 : 0;
        foreach (index, context : contexts) if (context == binding.context) depth = (int)index + 1;
        if (depth < 0 || depth < selected) continue;
        if (depth > selected) { result = {}; selected = depth; }
        result.consumed = true; result.context = binding.context;
        if (binding.sequence.count == keys.count)
        {
            result.exact = {repeat && !binding.repeatable ? (action::Id)0 : binding.action, binding.context, true};
        }
        else { result.pending = true; }
    }
    return result;
}
fn Match? Keymap.match_sequence(&self, Sequence keys, Context[] contexts = {}, bool repeat = false) =>
    lookup(self, keys, contexts, repeat, false)!.exact;
// The closest context with any matching prefix wins as a scope. Ancestor/global
// exact matches cannot steal a deeper scope's pending chord.
fn Prefix? Keymap.prefix(&self, Sequence keys, Context[] contexts = {}, bool repeat = false, Evidence* evidence = null) =>
    lookup(self, keys, contexts, repeat, true, false, (Context)0, evidence);
fn Prefix? Keymap.prefix_in(&self, Sequence keys, Context scope, bool repeat = false, Evidence* evidence = null)
{
    Context[1] contexts = {scope};
    return lookup(self, keys, scope ? contexts[..] : (Context[]){}, repeat, true, true, scope, evidence);
}
fn bool Keymap.same(&self, Keymap* other)
{
    if (!other || !self.valid() || !other.valid() || self.revision != other.revision || self.count != other.count || self.ordered != other.ordered || self.has_keyboard != other.has_keyboard || self.timeout_policy != other.timeout_policy) return false;
    if (self.has_keyboard && !self.keyboard.same(&other.keyboard)!!) return false;
    for (uint i = 0; i < self.count; i++)
    {
        Binding a = self.entries[i]; Binding b = other.entries[i];
        if (a.context != b.context || a.action != b.action || a.repeatable != b.repeatable || a.kind != b.kind || a.source != b.source || a.logical.count != b.logical.count || a.policy != b.policy) return false;
        if (a.logical.count ? !a.logical.same(&b.logical) : !a.sequence.equals(b.sequence)) return false;
    }
    return true;
}
