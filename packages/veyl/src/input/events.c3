// Public C3 event values. Native packets stay in the private platform adapter.
module input;
import std::math;
excuse { OVERFLOW, INVALID_EVENT, PLATFORM_ERROR }
const CAPACITY = 128;
enum Kind : uint { NONE, MOVE, PRESS, RELEASE, WHEEL, CANCEL, KEY_DOWN, KEY_UP, FOCUS_IN, FOCUS_OUT, RESIZE }
enum Key : uint { NONE, TAB, ENTER, SPACE, ESCAPE }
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
    switch (self.kind)
    {
        case Kind.MOVE: case Kind.PRESS: case Kind.RELEASE: case Kind.WHEEL:
            return math::is_finite(self.x) && math::is_finite(self.y) && math::is_finite(self.delta);
        case Kind.KEY_DOWN: case Kind.KEY_UP: return self.key >= Key.TAB && self.key <= Key.ESCAPE;
        case Kind.RESIZE: return self.size.width <= 16384 && self.size.height <= 16384;
        case Kind.CANCEL: case Kind.FOCUS_IN: case Kind.FOCUS_OUT: return true;
        default: return false;
    }
}
fn Event[]? Batch.events(&self)
{
    if (self.count > CAPACITY) return INVALID_EVENT~;
    return self.storage[:self.count];
}
