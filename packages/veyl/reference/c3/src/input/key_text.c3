// Copied keyboard text and acknowledgement values. No native MSG/keyboard state.
module input;
import text::unicode;
const KEY_TEXT_LIMIT = 256;
enum KeyTextMode : uint { NONE, PREVIEW, PREFER_CHARACTER, REPLAY }
struct KeyTicket { ulong window, sequence; }
fn bool KeyTicket.valid(self) => (self.window == 0) == (self.sequence == 0);
fn bool KeyTicket.present(self) => self.window != 0 && self.sequence != 0;
struct KeyText { KeyTextMode mode; uint length; char[KEY_TEXT_LIMIT] storage; }
fn bool KeyText.valid(&self)
{
    if (self.mode < KeyTextMode.NONE || self.mode > KeyTextMode.REPLAY || self.length > KEY_TEXT_LIMIT) return false;
    if (self.mode == KeyTextMode.NONE) return self.length == 0;
    return unicode::single_line((String)self.storage[:self.length]);
}
fn String? KeyText.value(&self)
{
    if (!self.valid()) return INVALID_EVENT~;
    return (String)self.storage[:self.length];
}
fn KeyText? key_text(KeyTextMode mode, String value)
{
    if (value.len > KEY_TEXT_LIMIT) return OVERFLOW~;
    KeyText result = {.mode = mode, .length = (uint)value.len};
    foreach (index, byte : value) result.storage[index] = byte;
    if (!result.valid()) return INVALID_EVENT~;
    return result;
}
