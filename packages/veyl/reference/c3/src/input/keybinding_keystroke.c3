// Selected Zed f0d896f2c18a543335eb155f729d36b624695591 platform/keystroke.rs:
// :250-299 is_ime_in_progress / with_simulated_ime / is_modifier_key, :301-420
// KeybindingKeystroke, :422-474 is_printable_key (Apache-2.0). Original bounded
// C3 adaptation: copied values only, Windows display semantics (key/modifiers
// return the display pair), and fault returns instead of panics.
module input::keystroke;
import input, platform;
const String[] NON_PRINTABLE_KEYS @private = {
    "f1", "f2", "f3", "f4", "f5", "f6", "f7", "f8", "f9", "f10", "f11", "f12", "f13", "f14", "f15", "f16", "f17",
    "f18", "f19", "f20", "f21", "f22", "f23", "f24", "f25", "f26", "f27", "f28", "f29", "f30", "f31", "f32", "f33",
    "f34", "f35", "backspace", "delete", "left", "right", "up", "down", "pageup", "pagedown", "insert", "home", "end",
    "back", "forward", "escape"
};
const String[] MODIFIER_KEYS @private = { "shift", "control", "alt", "platform", "function" };
fn bool listed(String key, String[] names) @private
{
    foreach (entry : names) { if (equal(key, entry)) return true; }
    return false;
}
fn bool printable_key(String key) @private => key.len && !listed(key, NON_PRINTABLE_KEYS);
fn bool text_blocking(input::Modifiers modifiers) @private => (bool)(modifiers & (input::SUPER | input::CONTROL | input::FUNCTION | input::ALT));
fn bool Keystroke.is_modifier_key(&self) => self.valid() && listed(self.key.value()!!, MODIFIER_KEYS);
fn bool Keystroke.is_ime_in_progress(&self) =>
    self.valid() && !self.input.present && printable_key(self.key.value()!!) && !text_blocking(self.modifiers);
// Fills the input text the way a simulated dispatch would type it. Shifted
// printable keys are upper-cased for ASCII only; a shifted non-ASCII key keeps
// no input text rather than guessing a Unicode case mapping (pinned: to_uppercase).
fn Keystroke? Keystroke.with_simulated_ime(self)
{
    if (!self.valid()) return INVALID_KEYSTROKE~;
    if (self.input.present || text_blocking(self.modifiers)) return self;
    String key = self.key.value()!;
    String text = key; bool upper = false;
    if (equal(key, "space")) { text = " "; }
    else if (equal(key, "tab")) { text = "\t"; }
    else if (equal(key, "enter")) { text = "\n"; }
    else if (!printable_key(key)) { return self; }
    else { upper = (bool)(self.modifiers & input::SHIFT); }
    if (upper) { foreach (byte : key) { if (byte >= 0x80) return self; } }
    self.input.length = (uint)text.len; self.input.present = true;
    foreach (index, byte : text) self.input.storage[index] = upper && byte >= 'a' && byte <= 'z' ? byte - ('a' - 'A') : byte;
    return self;
}
struct KeybindingKeystroke { Keystroke keystroke; input::Modifiers display_modifiers; Name display_key; }
fn bool KeybindingKeystroke.valid(&self)
{
    if (!self.keystroke.valid()) return false;
    Keystroke display = {.modifiers = self.display_modifiers, .key = self.display_key};
    return display.valid();
}
fn KeybindingKeystroke? checked(KeybindingKeystroke self) @private
{
    if (!self.valid()) return INVALID_KEYSTROKE~;
    return self;
}
fn KeybindingKeystroke? from_keystroke(Keystroke keystroke) =>
    checked({keystroke, keystroke.modifiers, keystroke.key});
fn Name? raw_name(String source) @private
{
    if (!source.len) return INVALID_KEYSTROKE~;
    if (source.len > KEY_LIMIT) return CAPACITY~;
    Name result = {.length = (uint)source.len};
    foreach (index, byte : source) result.storage[index] = byte;
    return result;
}
fn KeybindingKeystroke? new_keybinding(Keystroke inner, input::Modifiers display_modifiers, String display_key) =>
    checked({inner, display_modifiers, raw_name(display_key)!});
fn Keystroke? KeybindingKeystroke.inner(&self)
{
    if (!self.valid()) return INVALID_KEYSTROKE~;
    return self.keystroke;
}
// Windows semantics: key/modifiers are the display pair. Returned key is a view
// into this value; copy it before the keystroke is changed or released.
fn String? KeybindingKeystroke.key(&self)
{
    if (!self.valid()) return INVALID_KEYSTROKE~;
    return self.display_key.value();
}
fn input::Modifiers? KeybindingKeystroke.modifiers(&self)
{
    if (!self.valid()) return INVALID_KEYSTROKE~;
    return self.display_modifiers;
}
// Setters are staged: a rejected value leaves both the inner and display pair unchanged.
fn void? KeybindingKeystroke.set_modifiers(&self, input::Modifiers modifiers)
{
    KeybindingKeystroke stage = *self;
    stage.keystroke.modifiers = modifiers; stage.display_modifiers = modifiers;
    *self = checked(stage)!;
}
fn void? KeybindingKeystroke.set_key(&self, String key)
{
    KeybindingKeystroke stage = *self;
    stage.keystroke.key = raw_name(key)!; stage.display_key = stage.keystroke.key;
    *self = checked(stage)!;
}
fn void? KeybindingKeystroke.remove_key_char(&self)
{
    KeybindingKeystroke stage = *self; stage.keystroke.input = {};
    *self = checked(stage)!;
}
fn String? KeybindingKeystroke.unparse(&self, char[] output, platform::OperatingSystem os)
{
    if (!self.valid()) return INVALID_KEYSTROKE~;
    Keystroke display = {.modifiers = self.display_modifiers, .key = self.display_key};
    return display.format(output, os);
}
