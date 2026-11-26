// Original bounded C3 adaptation of pinned GPUI platform/keystroke.rs parsing.
// Logical keys are copied strings, not assumed US virtual-key positions.
module input::keystroke;
import input, input::bindings, text::unicode, platform;
alias b = module input::bindings;
excuse { INVALID_KEYSTROKE, CAPACITY, OS_REQUIRED, UNSUPPORTED_KEY, UNREPRESENTABLE }
const KEY_LIMIT = 64;
const TEXT_LIMIT = 256;
const SOURCE_LIMIT = 384;
const SEQUENCE_LIMIT = 4;
const SEQUENCE_SOURCE_LIMIT = SOURCE_LIMIT * SEQUENCE_LIMIT;
struct Name { char[KEY_LIMIT] storage; uint length; }
struct InputText { char[TEXT_LIMIT] storage; uint length; bool present; }
struct Keystroke { input::Modifiers modifiers; Name key; InputText input; }
struct Sequence { Keystroke[SEQUENCE_LIMIT] storage; uint count; }
fn uint scalar(String source, uint* cursor) @private
{
    uint first = source[(*cursor)++];
    if (first < 128) return first;
    uint length = first < 0xe0 ? 2 : first < 0xf0 ? 3 : 4;
    uint value = first & (length == 2 ? 31 : length == 3 ? 15 : 7);
    for (uint i = 1; i < length; i++) value = (value << 6) | ((uint)source[(*cursor)++] & 63);
    return value;
}
fn bool space_in(String source) @private
{
    uint cursor = 0;
    while (cursor < source.len) { if (unicode::whitespace(scalar(source, &cursor))) return true; }
    return false;
}
fn bool equal(String a, String b) @private
{
    if (a.len != b.len) return false;
    foreach (index, byte : a) { if (byte != b[index]) return false; }
    return true;
}
fn char lower(char byte) @private => byte >= 'A' && byte <= 'Z' ? byte + ('a' - 'A') : byte;
fn bool is_word(String value, String expected) @private
{
    if (value.len != expected.len) return false;
    foreach (index, byte : value) { if (lower(byte) != expected[index]) return false; }
    return true;
}
fn bool Name.valid(&self) => self.length && self.length <= KEY_LIMIT && unicode::single_line((String)self.storage[:self.length]) &&
    !space_in((String)self.storage[:self.length]);
fn String? Name.value(&self)
{
    if (!self.valid()) return INVALID_KEYSTROKE~;
    return (String)self.storage[:self.length];
}
fn bool InputText.valid(&self) => self.length <= TEXT_LIMIT && (self.present == (self.length != 0)) && unicode::valid_utf8((String)self.storage[:self.length]);
fn String? InputText.value(&self)
{
    if (!self.valid()) return INVALID_KEYSTROKE~;
    return (String)self.storage[:self.length];
}
fn bool Keystroke.valid(&self)
{
    if (!input::valid_modifiers(self.modifiers) || !self.key.valid() || !self.input.valid()) return false;
    String key = self.key.value()!!;
    foreach (byte : key)
    {
        if ((byte >= 'A' && byte <= 'Z') || (byte == '-' && key.len != 1)) return false;
    }
    // Parser keywords resolve to their canonical modifier-key names.
    return !equal(key, "ctrl") && !equal(key, "cmd") && !equal(key, "win") && !equal(key, "super") && !equal(key, "fn") && !equal(key, "secondary");
}
fn bool Sequence.valid(&self)
{
    if (!self.count || self.count > SEQUENCE_LIMIT) return false;
    foreach (&key : self.storage[:self.count]) { if (!key.valid()) return false; }
    return true;
}
fn Name? name(String source) @private
{
    if (!source.len) return INVALID_KEYSTROKE~;
    if (source.len > KEY_LIMIT) return CAPACITY~;
    Name result = {.length = (uint)source.len};
    foreach (index, byte : source) result.storage[index] = lower(byte);
    if (!result.valid()) return INVALID_KEYSTROKE~;
    return result;
}
fn bool valid_os(platform::OperatingSystem os) @private => (uint)os <= (uint)platform::OperatingSystem.LINUX;
fn bool? modifier(String token, input::Modifiers* modifiers, bool has_os, platform::OperatingSystem os) @private
{
    if (is_word(token, "ctrl")) { *modifiers |= input::CONTROL; return true; }
    if (is_word(token, "alt")) { *modifiers |= input::ALT; return true; }
    if (is_word(token, "shift")) { *modifiers |= input::SHIFT; return true; }
    if (is_word(token, "fn")) { *modifiers |= input::FUNCTION; return true; }
    if (is_word(token, "cmd") || is_word(token, "win") || is_word(token, "super")) { *modifiers |= input::SUPER; return true; }
    if (is_word(token, "secondary"))
    {
        if (!has_os) return OS_REQUIRED~;
        *modifiers |= os == platform::OperatingSystem.MACOS ? input::SUPER : input::CONTROL; return true;
    }
    return false;
}
fn Keystroke? parse_internal(String source, bool has_os, platform::OperatingSystem os) @private
{
    if (source.len > SOURCE_LIMIT) return CAPACITY~;
    if (!source.len || !valid_os(os) || !unicode::valid_utf8(source)) return INVALID_KEYSTROKE~;
    Keystroke result;
    uint head_length = (uint)source.len;
    for (uint i = 0; (sz)i + 1 < source.len; i++)
    {
        if (source[i] != '-' || source[i + 1] != '>') continue;
        head_length = i;
        sz count = source.len - i - 2;
        if (!count) return INVALID_KEYSTROKE~;
        if (count > TEXT_LIMIT) return CAPACITY~;
        result.input.present = true; result.input.length = (uint)count;
        for (uint j = 0; j < count; j++) result.input.storage[j] = source[i + 2 + j];
        break;
    }
    String head = source[:head_length];
    if (!head.len || space_in(head)) return INVALID_KEYSTROKE~;
    bool minus = head[head.len - 1] == '-' && (head.len == 1 || head[head.len - 2] == '-');
    uint parse_length = head_length;
    if (minus) { result.key = name("-")!; parse_length = head.len == 1 ? 0 : head_length - 2; }
    uint cursor = 0;
    while (cursor < parse_length)
    {
        uint start = cursor;
        while (cursor < parse_length && head[cursor] != '-') cursor++;
        if (cursor == start) return INVALID_KEYSTROKE~;
        String token = head[start:cursor - start];
        if (!modifier(token, &result.modifiers, has_os, os)!)
        {
            if (minus || cursor < parse_length) return INVALID_KEYSTROKE~;
            result.key = name(token)!;
            if (token.len == 1 && token[0] >= 'A' && token[0] <= 'Z') result.modifiers |= input::SHIFT;
        }
        if (cursor < parse_length)
        {
            cursor++;
            if (cursor == parse_length) return INVALID_KEYSTROKE~;
        }
    }
    if (!result.key.length)
    {
        input::Modifiers bit; String key;
        if (result.modifiers & input::SHIFT) { bit = input::SHIFT; key = "shift"; }
        else if (result.modifiers & input::CONTROL) { bit = input::CONTROL; key = "control"; }
        else if (result.modifiers & input::ALT) { bit = input::ALT; key = "alt"; }
        else if (result.modifiers & input::SUPER) { bit = input::SUPER; key = "platform"; }
        else if (result.modifiers & input::FUNCTION) { bit = input::FUNCTION; key = "function"; }
        else { return INVALID_KEYSTROKE~; }
        result.modifiers &= ~bit; result.key = name(key)!;
    }
    if (!result.valid()) return INVALID_KEYSTROKE~;
    return result;
}
fn Keystroke? parse(String source) => parse_internal(source, false, platform::OperatingSystem.WINDOWS);
fn Keystroke? parse_with_os(String source, platform::OperatingSystem os) => parse_internal(source, true, os);
// Byte span of one whitespace-separated keystroke token in the parsed source.
struct Span { uint index, offset, length; }
// Load trace: spans of parsed tokens plus the failing token, when one failed.
// A whole-source failure (size, UTF-8, OS) leaves has_failed false.
struct SequenceTrace { Span[SEQUENCE_LIMIT] tokens; uint count; Span failed; bool has_failed; }
fn Sequence? parse_sequence_internal(String source, bool has_os, platform::OperatingSystem os, SequenceTrace* trace = null) @private
{
    if (trace) *trace = {};
    if (source.len > SEQUENCE_SOURCE_LIMIT) return CAPACITY~;
    if (!valid_os(os) || !unicode::valid_utf8(source)) return INVALID_KEYSTROKE~;
    Sequence result; uint cursor = 0;
    while (cursor < source.len)
    {
        uint next = cursor;
        if (unicode::whitespace(scalar(source, &next))) { cursor = next; continue; }
        uint start = cursor;
        do
        {
            cursor = next;
            if (cursor == source.len) break;
            next = cursor;
        } while (!unicode::whitespace(scalar(source, &next)));
        Span span = {result.count, start, cursor - start};
        if (trace) { trace.failed = span; trace.has_failed = true; }
        if (result.count == SEQUENCE_LIMIT) return CAPACITY~;
        result.storage[result.count] = parse_internal(source[start:cursor - start], has_os, os)!;
        if (trace) { trace.tokens[result.count] = span; trace.count = result.count + 1; trace.has_failed = false; }
        result.count++;
    }
    if (!result.count) return INVALID_KEYSTROKE~;
    return result;
}
fn Sequence? parse_sequence(String source) => parse_sequence_internal(source, false, platform::OperatingSystem.WINDOWS);
fn Sequence? parse_sequence_with_os(String source, platform::OperatingSystem os) => parse_sequence_internal(source, true, os);
fn Sequence? parse_sequence_traced(String source, platform::OperatingSystem os, SequenceTrace* trace) => parse_sequence_internal(source, true, os, trace);
struct Formatted @private { char[SOURCE_LIMIT] storage; uint length; }
fn void? append(Formatted* result, String text) @private
{
    if (text.len > (sz)SOURCE_LIMIT - result.length) return CAPACITY~;
    foreach (index, byte : text) result.storage[result.length + index] = byte;
    result.length += (uint)text.len;
}
fn String? Keystroke.format(&self, char[] output, platform::OperatingSystem os, bool include_input = false)
{
    if (!self.valid() || !valid_os(os)) return INVALID_KEYSTROKE~;
    String key = self.key.value()!;
    if ((equal(key, "shift") && (self.modifiers & input::SHIFT)) ||
        (equal(key, "alt") && (self.modifiers & (input::ALT | input::SHIFT | input::CONTROL)))) return UNREPRESENTABLE~;
    Formatted result;
    if (self.modifiers & input::FUNCTION) append(&result, "fn-")!;
    if (self.modifiers & input::CONTROL) append(&result, "ctrl-")!;
    if (self.modifiers & input::ALT) append(&result, "alt-")!;
    if (self.modifiers & input::SUPER) append(&result, os == platform::OperatingSystem.WINDOWS ? "win-" : os == platform::OperatingSystem.MACOS ? "cmd-" : "super-")!;
    if (self.modifiers & input::SHIFT) append(&result, "shift-")!;
    append(&result, key)!;
    if (include_input && self.input.present) { append(&result, "->")!; append(&result, self.input.value()!)!; }
    if (output.len < result.length) return CAPACITY~;
    for (uint i = 0; i < result.length; i++) output[i] = result.storage[i];
    return (String)output[:result.length];
}
fn String? Sequence.format(&self, char[] output, platform::OperatingSystem os, bool include_input = false)
{
    if (!self.valid()) return INVALID_KEYSTROKE~;
    char[SEQUENCE_SOURCE_LIMIT] stage; uint length = 0;
    foreach (index, &key : self.storage[:self.count])
    {
        if (include_input && key.input.present && space_in(key.input.value()!)) return UNREPRESENTABLE~;
        char[SOURCE_LIMIT] temporary;
        String text = key.format(temporary[..], os, include_input)!;
        if (index) stage[length++] = ' ';
        if (text.len > (sz)SEQUENCE_SOURCE_LIMIT - length) return CAPACITY~;
        foreach (offset, byte : text) stage[length + offset] = byte;
        length += (uint)text.len;
    }
    if (output.len < length) return CAPACITY~;
    for (uint i = 0; i < length; i++) output[i] = stage[i];
    return (String)output[:length];
}
fn Keystroke Keystroke.without_input(self) { self.input = {}; return self; }
fn b::Stroke? Keystroke.to_named(&self)
{
    if (!self.valid()) return INVALID_KEYSTROKE~;
    if (self.input.present) return UNSUPPORTED_KEY~;
    String key = self.key.value()!;
    foreach (entry : NAMED_KEYS) { if (equal(key, entry.name)) return {entry.key, self.modifiers}; }
    return UNSUPPORTED_KEY~;
}
fn Keystroke? from_named(b::Stroke key)
{
    if (!key.valid()) return INVALID_KEYSTROKE~;
    foreach (entry : NAMED_KEYS) { if (entry.key == key.key) return {.modifiers = key.modifiers, .key = name(entry.name)!}; }
    return UNSUPPORTED_KEY~;
}
