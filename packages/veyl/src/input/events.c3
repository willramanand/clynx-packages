// Public C3 event values. Native packets stay in the private platform adapter.
module input;
import std::math;
excuse { OVERFLOW, INVALID_EVENT, PLATFORM_ERROR }
const CAPACITY = 128;
enum Kind : uint { NONE, MOVE, PRESS, RELEASE, WHEEL, CANCEL, KEY_DOWN, KEY_UP, FOCUS_IN, FOCUS_OUT, RESIZE, TEXT }
enum Key : uint { NONE, TAB, ENTER, SPACE, ESCAPE, LEFT, RIGHT, HOME, END, BACKSPACE, DELETE, A, Z, Y, C, V, X }
typedef Scalar = uint;
fn bool valid_scalar(Scalar value) => (uint)value <= 0x10ffff && ((uint)value < 0xd800 || (uint)value > 0xdfff);
typedef Modifiers = uint;
const SHIFT = (Modifiers)1;
const CONTROL = (Modifiers)2;
const ALT = (Modifiers)4;
struct Size { uint width, height; }
struct Event
{
    Kind kind;
    float x, y, delta;
    Key key;
    Modifiers modifiers;
    bool repeat;
    Size size;
    Scalar scalar;
}
struct Batch
{
    Size size;
    float mouse_x, mouse_y;
    bool down, dirty, focused;
    uint count;
    Event[CAPACITY] storage;
}
fn bool Event.valid(self)
{
    if ((uint)self.modifiers & ~7U) return false;
    if (self.key < Key.NONE || self.key > Key.X || !math::is_finite(self.x) || !math::is_finite(self.y) || !math::is_finite(self.delta)) return false;
    if (self.kind != Kind.TEXT && self.scalar) return false;
    switch (self.kind)
    {
        case Kind.MOVE: case Kind.PRESS: case Kind.RELEASE: case Kind.WHEEL:
            return math::is_finite(self.x) && math::is_finite(self.y) && math::is_finite(self.delta);
        case Kind.KEY_DOWN: case Kind.KEY_UP: return self.key >= Key.TAB && self.key <= Key.X;
        case Kind.TEXT: return valid_scalar(self.scalar) && self.key == Key.NONE;
        case Kind.RESIZE: return self.size.width <= 16384 && self.size.height <= 16384;
        case Kind.CANCEL: case Kind.FOCUS_IN: case Kind.FOCUS_OUT: return true;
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
