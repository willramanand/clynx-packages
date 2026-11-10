// Portable named keys, separate from Unicode text delivery. Old values remain
// stable; this is an incremental key set, not a keyboard-layout/scancode API.
module input;
enum Key : uint
{
    NONE, TAB, ENTER, SPACE, ESCAPE, LEFT, RIGHT, HOME, END, BACKSPACE, DELETE, A, Z, Y, C, V, X,
    B, D, E, F, G, H, I, J, K, L, M, N, O, P, Q, R, S, T, U, W, UP, DOWN, PAGE_UP, PAGE_DOWN, INSERT, PRINT_SCREEN, PAUSE, CAPS_LOCK, NUM_LOCK, SCROLL_LOCK, DIGIT_0, DIGIT_1, DIGIT_2, DIGIT_3, DIGIT_4, DIGIT_5, DIGIT_6, DIGIT_7, DIGIT_8, DIGIT_9, F1, F2, F3, F4, F5, F6, F7, F8, F9, F10, F11, F12, F13, F14, F15, F16, F17, F18, F19, F20, F21, F22, F23, F24
}
const Key LAST_KEY = Key.F24;
typedef Modifiers = uint;
const SHIFT = (Modifiers)1;
const CONTROL = (Modifiers)2;
const ALT = (Modifiers)4;
const SUPER = (Modifiers)8;
const ALL_MODIFIERS = (Modifiers)15;
fn bool known_key(Key key) => key >= Key.NONE && key <= LAST_KEY;
fn bool valid_modifiers(Modifiers modifiers) => !((uint)modifiers & ~(uint)ALL_MODIFIERS);
