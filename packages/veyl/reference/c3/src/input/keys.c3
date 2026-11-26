// Portable named keys, separate from Unicode text delivery. Old values remain
// stable; this is an incremental key set, not a keyboard-layout/scancode API.
module input;
enum Key : uint
{
    NONE, TAB, ENTER, SPACE, ESCAPE, LEFT, RIGHT, HOME, END, BACKSPACE, DELETE, A, Z, Y, C, V, X,
    B, D, E, F, G, H, I, J, K, L, M, N, O, P, Q, R, S, T, U, W, UP, DOWN, PAGE_UP, PAGE_DOWN, INSERT, PRINT_SCREEN, PAUSE, CAPS_LOCK, NUM_LOCK, SCROLL_LOCK, DIGIT_0, DIGIT_1, DIGIT_2, DIGIT_3, DIGIT_4, DIGIT_5, DIGIT_6, DIGIT_7, DIGIT_8, DIGIT_9, F1, F2, F3, F4, F5, F6, F7, F8, F9, F10, F11, F12, F13, F14, F15, F16, F17, F18, F19, F20, F21, F22, F23, F24,
    OEM_1, OEM_PLUS, OEM_COMMA, OEM_MINUS, OEM_PERIOD, OEM_2, OEM_3, OEM_4, OEM_5, OEM_6, OEM_7, OEM_8, OEM_102, NUMPAD_0, NUMPAD_1, NUMPAD_2, NUMPAD_3, NUMPAD_4, NUMPAD_5, NUMPAD_6, NUMPAD_7, NUMPAD_8, NUMPAD_9, NUMPAD_MULTIPLY, NUMPAD_ADD, NUMPAD_SEPARATOR, NUMPAD_SUBTRACT, NUMPAD_DECIMAL, NUMPAD_DIVIDE, NUMPAD_ENTER, MODIFIER_SHIFT, MODIFIER_CONTROL, MODIFIER_ALT, MODIFIER_SUPER, MODIFIER_FUNCTION, CONTEXT_MENU, ABNT_C1
}
const Key LAST_KEY = Key.ABNT_C1;
typedef Modifiers = uint;
const SHIFT = (Modifiers)1;
const CONTROL = (Modifiers)2;
const ALT = (Modifiers)4;
const SUPER = (Modifiers)8;
const FUNCTION = (Modifiers)16;
const ALL_MODIFIERS = (Modifiers)31;
fn bool known_key(Key key) => key >= Key.NONE && key <= LAST_KEY;
fn bool valid_modifiers(Modifiers modifiers) => !((uint)modifiers & ~(uint)ALL_MODIFIERS);

// Keys that may produce text require native preview/ticket evidence before a
// shortcut can consume them. OEM names identify slots, not US punctuation.
fn bool extended_text_key(Key key) => (key >= Key.OEM_1 && key <= Key.NUMPAD_DIVIDE) || key == Key.ABNT_C1;
fn bool enter_key(Key key) => key == Key.ENTER || key == Key.NUMPAD_ENTER;
