// Selected Zed f0d896f2c18a543335eb155f729d36b624695591 keymap/binding.rs:9-166
// (KeyBinding load/load_internal, with_meta/set_meta/meta, action_input,
// KeyBindingMetaIndex) and platform/keystroke.rs:51-71 InvalidKeystrokeError
// (Apache-2.0). Original bounded C3 adaptation. Keymap text is untrusted: the
// keystroke source, keystroke count and action-input text are capped, and a
// failed load reports a trace (stage, fault, keystroke index, byte span) in
// place of the pinned error's copied keystroke string.
// KeyBinding is a copied value: it holds the portable action::Id, not an action
// payload lease; typed payload ownership stays with NamedKeymap/BindingSpec.
module input::key_binding;
import input, input::keystroke, input::keyboard, input::context, gpui::action, platform, text::unicode;
alias ks = module input::keystroke;
alias kb = module input::keyboard;
alias kc = module input::context;
excuse { INVALID_BINDING, NOT_PRESENT, CAPACITY }
const SOURCE_LIMIT = ks::SEQUENCE_SOURCE_LIMIT;
const SEQUENCE_LIMIT = ks::SEQUENCE_LIMIT;
const ACTION_INPUT_LIMIT = 1024;
// User-defined index into a caller-owned metadata store (KeyBindingMetaIndex).
typedef MetaIndex = uint;
enum LoadStage : uint { NONE, SOURCE, KEYSTROKE, MAPPING, ACTION, PREDICATE, ACTION_INPUT }
// keystroke_index/offset/length locate the failing keystroke token in the source
// for KEYSTROKE and MAPPING; a CAPACITY offset is the first byte past the cap.
struct LoadTrace { LoadStage stage; fault cause; uint keystroke_index, offset, length; }
struct LoadSpec
{
    String keystrokes; action::Id action; kc::Predicate* predicate;
    bool use_key_equivalents;
    String action_input; bool has_action_input;
}
struct KeyBinding
{
    ks::KeybindingKeystroke[SEQUENCE_LIMIT] strokes; uint count;
    action::Id command;
    kc::Predicate condition; bool has_predicate;
    MetaIndex meta_index; bool has_meta;
    char[ACTION_INPUT_LIMIT] input_text; uint action_input_length; bool has_action_input;
}
fn bool KeyBinding.valid(&self)
{
    if (!self || !self.count || self.count > SEQUENCE_LIMIT || !self.command) return false;
    foreach (&keystroke : self.strokes[:self.count]) { if (!keystroke.valid()) return false; }
    if (self.has_predicate ? !self.condition.valid() : self.condition.count != 0) return false;
    if (!self.has_meta && self.meta_index) return false;
    if (self.action_input_length > ACTION_INPUT_LIMIT || (!self.has_action_input && self.action_input_length)) return false;
    return unicode::valid_utf8((String)self.input_text[:self.action_input_length]);
}
fn void fail(LoadTrace* trace, LoadStage stage, fault cause, uint index = 0, uint offset = 0, uint length = 0) @private
{
    if (trace) *trace = {stage, cause, index, offset, length};
}
fn KeyBinding*? stage_binding(LoadSpec spec, LoadTrace* trace) @private
{
    if (spec.keystrokes.len > SOURCE_LIMIT)
    {
        fail(trace, LoadStage.SOURCE, CAPACITY, 0, SOURCE_LIMIT);
        return CAPACITY~;
    }
    if (!spec.action) { fail(trace, LoadStage.ACTION, INVALID_BINDING); return INVALID_BINDING~; }
    if (spec.predicate && !spec.predicate.valid()) { fail(trace, LoadStage.PREDICATE, INVALID_BINDING); return INVALID_BINDING~; }
    if (spec.has_action_input)
    {
        if (spec.action_input.len > ACTION_INPUT_LIMIT)
        { fail(trace, LoadStage.ACTION_INPUT, CAPACITY, 0, ACTION_INPUT_LIMIT); return CAPACITY~; }
        if (!unicode::valid_utf8(spec.action_input)) { fail(trace, LoadStage.ACTION_INPUT, INVALID_BINDING, 0, 0, (uint)spec.action_input.len); return INVALID_BINDING~; }
    }
    else if (spec.action_input.len) { fail(trace, LoadStage.ACTION_INPUT, INVALID_BINDING); return INVALID_BINDING~; }
    KeyBinding* result = mem::new(KeyBinding);
    result.command = spec.action;
    if (spec.predicate) { result.condition = *spec.predicate; result.has_predicate = true; }
    result.has_action_input = spec.has_action_input; result.action_input_length = (uint)spec.action_input.len;
    foreach (index, byte : spec.action_input) result.input_text[index] = byte;
    return result;
}
// Pinned load: whitespace-separated keystrokes parsed with the host OS (so
// `secondary-` resolves), each mapped through the keyboard mapper. A null mapper
// is the pinned DummyKeyboardMapper. On success the trace stage is NONE.
fn KeyBinding? load(LoadSpec spec, platform::OperatingSystem os, kb::Snapshot* mapper = null, LoadTrace* trace = null)
{
    if (trace) *trace = {};
    KeyBinding* stage = stage_binding(spec, trace)!; defer mem::free(stage);
    ks::SequenceTrace* tokens = mem::new(ks::SequenceTrace); defer mem::free(tokens);
    ks::Sequence? parsed = ks::parse_sequence_traced(spec.keystrokes, os, tokens);
    if (catch cause = parsed)
    {
        if (tokens.has_failed) { fail(trace, LoadStage.KEYSTROKE, cause, tokens.failed.index, tokens.failed.offset, tokens.failed.length); }
        else { fail(trace, LoadStage.SOURCE, cause, 0, 0, (uint)spec.keystrokes.len); }
        return cause~;
    }
    foreach (index, keystroke : parsed.storage[:parsed.count])
    {
        ks::KeybindingKeystroke? mapped = kb::new_with_mapper(keystroke, spec.use_key_equivalents, mapper);
        if (catch cause = mapped)
        {
            ks::Span span = tokens.tokens[index];
            fail(trace, LoadStage.MAPPING, cause, span.index, span.offset, span.length);
            return cause~;
        }
        stage.strokes[index] = mapped;
    }
    stage.count = parsed.count;
    if (!stage.valid()) { fail(trace, LoadStage.SOURCE, INVALID_BINDING); return INVALID_BINDING~; }
    return *stage;
}
fn ks::KeybindingKeystroke[]? KeyBinding.keystrokes(&self)
{
    if (!self.valid()) return INVALID_BINDING~;
    return self.strokes[:self.count];
}
fn action::Id? KeyBinding.action(&self)
{
    if (!self.valid()) return INVALID_BINDING~;
    return self.command;
}
fn kc::Predicate? KeyBinding.predicate(&self)
{
    if (!self.valid()) return INVALID_BINDING~;
    if (!self.has_predicate) return NOT_PRESENT~;
    return self.condition;
}
fn MetaIndex? KeyBinding.meta(&self)
{
    if (!self.valid()) return INVALID_BINDING~;
    if (!self.has_meta) return NOT_PRESENT~;
    return self.meta_index;
}
fn void? KeyBinding.set_meta(&self, MetaIndex meta)
{
    if (!self.valid()) return INVALID_BINDING~;
    self.meta_index = meta; self.has_meta = true;
}
fn KeyBinding? KeyBinding.with_meta(self, MetaIndex meta)
{
    self.set_meta(meta)!; return self;
}
// View into this binding; copy it before the binding changes or is released.
fn String? KeyBinding.action_input(&self)
{
    if (!self.valid()) return INVALID_BINDING~;
    if (!self.has_action_input) return NOT_PRESENT~;
    return (String)self.input_text[:self.action_input_length];
}
