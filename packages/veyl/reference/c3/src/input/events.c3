// Public C3 event values. Native packets stay in the private platform adapter.
module input;
import std::math, text::unicode;
excuse { OVERFLOW, INVALID_EVENT, PLATFORM_ERROR, KEY_PENDING, STALE_KEY }
const CAPACITY = 128;
enum Kind : uint { NONE, MOVE, PRESS, RELEASE, WHEEL, CANCEL, KEY_DOWN, KEY_UP, FOCUS_IN, FOCUS_OUT, RESIZE, TEXT, COMPOSITION_START, COMPOSITION_UPDATE, COMPOSITION_COMMIT, COMPOSITION_END, TEXT_BOUNDARY, KEYBOARD_LAYOUT, MODIFIERS_CHANGED, MODIFIERS_SYNC, WHEEL_HORIZONTAL, LEAVE, FILE_ENTER, FILE_PENDING, FILE_SUBMIT, FILE_EXIT, PREFERENCES_CHANGED }
enum MouseButton : uint { NONE, LEFT, RIGHT, MIDDLE, BACK, FORWARD }
typedef Scalar = uint;
fn bool valid_scalar(Scalar value) => (uint)value <= 0x10ffff && ((uint)value < 0xd800 || (uint)value > 0xdfff);
struct Size { uint width, height; }
struct TextTarget { ulong tree, generation; uint slot; }
fn bool TextTarget.equals(self, TextTarget other) => self.tree == other.tree && self.generation == other.generation && self.slot == other.slot;
struct TextInput { TextTarget target; float x, y, width, height; bool composing; }
fn bool TextInput.valid(self)
{
    if (!math::is_finite(self.x) || !math::is_finite(self.y) || !math::is_finite(self.width) || !math::is_finite(self.height)) return false;
    if (!self.target.slot) return !self.target.tree && !self.target.generation && !self.x && !self.y && !self.width && !self.height && !self.composing;
    return self.target.tree && self.target.generation && self.x >= 0 && self.y >= 0 && self.width > 0 && self.height > 0 &&
        self.x + self.width <= 16384 && self.y + self.height <= 16384;
}
const COMPOSITION_LIMIT = 2048;
struct CompositionText { uint length, anchor, caret; char[COMPOSITION_LIMIT] storage; }
fn bool CompositionText.valid(&self)
{
    if (self.length > COMPOSITION_LIMIT || self.anchor > self.length || self.caret > self.length) return false;
    String value = (String)self.storage[:self.length];
    if (!unicode::valid_utf8(value)) return false;
    return (self.anchor == self.length || (value[self.anchor] & 0xc0) != 0x80) &&
        (self.caret == self.length || (value[self.caret] & 0xc0) != 0x80);
}
fn String? CompositionText.value(&self)
{
    if (!self.valid()) return INVALID_EVENT~;
    return (String)self.storage[:self.length];
}
fn CompositionText? composition(String value, uint anchor, uint caret)
{
    if (value.len > COMPOSITION_LIMIT) return OVERFLOW~;
    CompositionText result = {.length = (uint)value.len, .anchor = anchor, .caret = caret};
    foreach (index, byte : value) result.storage[index] = byte;
    if (!result.valid()) return INVALID_EVENT~;
    return result;
}
struct Event
{
    Kind kind;
    float x, y, delta;
    Key key;
    Modifiers modifiers;
    bool repeat;
    Size size;
    Scalar scalar;
    CompositionText composition;
    KeyText key_text;
    KeyTicket key_ticket;
    bool caps_lock;
    MouseButton button, pressed_button;
    ulong click_count;
    ulong file_window,file_session; uint file_first,file_count;
    ScrollInput scroll; // absent metadata preserves legacy raw-turn wheel callers
}
// Zero metadata preserves authored primary events from the original facade.
fn bool Event.primary(self) => self.button==MouseButton.NONE || self.button==MouseButton.LEFT;
struct Batch
{
    Size size;
    float mouse_x, mouse_y;
    bool down, dirty, focused;
    uint count;
    Event[CAPACITY] storage;
    FilePaths files;
}
fn bool Event.valid(self)
{
    if(!self.scroll.valid() || (self.scroll.enabled && self.kind!=Kind.WHEEL && self.kind!=Kind.WHEEL_HORIZONTAL))return false;
    if(file_kind(self.kind)){if(!self.file_window||!self.file_session||self.file_count>FILE_PATH_COUNT||self.file_first>FILE_PATH_COUNT||self.file_count>FILE_PATH_COUNT-self.file_first)return false;if(self.kind==Kind.FILE_ENTER ? !self.file_count : (bool)(self.file_first||self.file_count))return false;}
    else if(self.file_window||self.file_session||self.file_first||self.file_count){return false;}
    if ((uint)self.button>5 || (uint)self.pressed_button>5) return false;
    if (self.kind!=Kind.PRESS && self.kind!=Kind.RELEASE && (self.button!=MouseButton.NONE || self.click_count)) return false;
    if (self.kind!=Kind.MOVE && self.pressed_button!=MouseButton.NONE) return false;
    if (!self.key_text.valid() || !self.key_ticket.valid()) return false;
    if (self.kind != Kind.KEY_DOWN && (self.key_text.mode != KeyTextMode.NONE || self.key_ticket.present())) return false;
    if ((self.key_text.mode == KeyTextMode.PREVIEW || self.key_text.mode == KeyTextMode.PREFER_CHARACTER) && !self.key_ticket.present()) return false;
    if (self.key_text.mode == KeyTextMode.REPLAY && self.key_ticket.present()) return false;
    if (!valid_modifiers(self.modifiers)) return false;
    if (!known_key(self.key) || !math::is_finite(self.x) || !math::is_finite(self.y) || !math::is_finite(self.delta)) return false;
    if (self.kind != Kind.TEXT && self.scalar) return false;
    if (self.kind != Kind.MODIFIERS_CHANGED && self.kind != Kind.MODIFIERS_SYNC && self.caps_lock) return false;
    if (self.kind == Kind.COMPOSITION_UPDATE || self.kind == Kind.COMPOSITION_COMMIT)
    {
        return self.key == Key.NONE && self.composition.valid();
    }
    if (self.composition.length || self.composition.anchor || self.composition.caret) return false;
    switch (self.kind)
    {
        case Kind.MOVE: case Kind.PRESS: case Kind.RELEASE: case Kind.WHEEL: case Kind.WHEEL_HORIZONTAL: case Kind.LEAVE: case Kind.FILE_ENTER: case Kind.FILE_PENDING: case Kind.FILE_SUBMIT: case Kind.FILE_EXIT:
            return math::is_finite(self.x) && math::is_finite(self.y) && math::is_finite(self.delta);
        case Kind.KEY_DOWN: case Kind.KEY_UP: return self.key != Key.NONE;
        case Kind.TEXT: return valid_scalar(self.scalar) && self.key == Key.NONE;
        case Kind.RESIZE: return self.size.width <= 16384 && self.size.height <= 16384;
        case Kind.CANCEL: case Kind.FOCUS_IN: case Kind.FOCUS_OUT: return true;
        case Kind.COMPOSITION_START: case Kind.COMPOSITION_END: return self.key == Key.NONE;
        case Kind.TEXT_BOUNDARY: case Kind.KEYBOARD_LAYOUT: return self.key == Key.NONE;
        case Kind.MODIFIERS_CHANGED: case Kind.MODIFIERS_SYNC: case Kind.PREFERENCES_CHANGED: return self.key == Key.NONE && !self.repeat;
        default: return false;
    }
}
fn String? encode(Scalar scalar, char[] output)
{
    if (!valid_scalar(scalar)) return INVALID_EVENT~;
    uint value = (uint)scalar;
    sz length = value < 0x80 ? 1 : value < 0x800 ? 2 : value < 0x10000 ? 3 : 4;
    if (output.len < length) return INVALID_EVENT~;
    if (length == 1) { output[0] = (char)value; }
    else
    {
        for (sz i = length - 1; i > 0; i--) { output[i] = (char)(0x80 | (value & 63)); value >>= 6; }
        output[0] = (char)((length == 2 ? 0xc0 : length == 3 ? 0xe0 : 0xf0) | value);
    }
    return (String)output[:length];
}
fn Event[]? Batch.events(&self)
{
    if (self.count > CAPACITY) return INVALID_EVENT~;
    return self.storage[:self.count];
}
