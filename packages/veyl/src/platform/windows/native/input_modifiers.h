#ifndef GPUI_C3_INPUT_MODIFIERS_H
#define GPUI_C3_INPUT_MODIFIERS_H
// Original selected GPUI Windows modifier-change adaptation. Reference:
// f0d896f2c18a543335eb155f729d36b624695591 gpui_windows/src/events.rs.
// Copied aggregate state only. Modifier keys do not enter text preview/tickets.
#include <windows.h>
#include <stdint.h>
#include "window.h"
typedef SHORT (WINAPI *InputKeyStateFn)(int);
typedef struct { uint32_t modifiers, caps_lock, initialized; } InputModifiers;
static int input_reserved_system_key(uint32_t vk) {
    return vk == VK_F4 || vk == VK_SPACE || vk == VK_TAB || vk == VK_RETURN || vk == VK_ESCAPE;
}
static int input_modifier_message(uint32_t vk) {
    switch (vk) {
    case VK_SHIFT: case VK_LSHIFT: case VK_RSHIFT:
    case VK_CONTROL: case VK_LCONTROL: case VK_RCONTROL:
    case VK_MENU: case VK_LMENU: case VK_RMENU:
    case VK_LWIN: case VK_RWIN: return 1;
    default: return 0;
    }
}
static int input_modifiers_change(InputKeyStateFn state, InputModifiers* prior, int sync, InputEvent* output) {
    if (!state || !prior || !output || (sync != 0 && sync != 1) || prior->initialized > 1 ||
        prior->caps_lock > 1 || (prior->modifiers & ~(INPUT_SHIFT | INPUT_CONTROL | INPUT_ALT | INPUT_SUPER))) return -1;
    uint32_t shift = state(VK_SHIFT) & 0x8000 ? INPUT_SHIFT : 0;
    uint32_t control = state(VK_CONTROL) & 0x8000 ? INPUT_CONTROL : 0;
    uint32_t alt = state(VK_MENU) & 0x8000 ? INPUT_ALT : 0;
    uint32_t left_win = state(VK_LWIN) & 0x8000 ? INPUT_SUPER : 0;
    uint32_t right_win = state(VK_RWIN) & 0x8000 ? INPUT_SUPER : 0;
    InputModifiers result = {shift | control | alt | left_win | right_win, (uint32_t)(state(VK_CAPITAL) & 1), 1};
    if (!sync && prior->initialized && prior->modifiers == result.modifiers && prior->caps_lock == result.caps_lock) return 0;
    InputEvent event = {0}; event.kind = sync ? INPUT_MODIFIERS_SYNC : INPUT_MODIFIERS_CHANGED;
    event.modifiers = result.modifiers;
    // Private tagged payload: scalar is a bounded Caps Lock flag for these two
    // event kinds. C3 exposes a bool and never presents it as a text scalar.
    event.scalar = result.caps_lock;
    *prior = result; *output = event; return 1;
}
#endif
