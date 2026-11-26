#pragma once
// Original mapping from Win32 named virtual keys to portable values. Text is
// delivered independently through the Unicode/IMM adapters.
#include <windows.h>
#include "window.h"
static uint32_t input_key_code(uint32_t key) {
    static const uint32_t letters[26] = {
        INPUT_KEY_A, INPUT_KEY_B, INPUT_KEY_C, INPUT_KEY_D, INPUT_KEY_E, INPUT_KEY_F, INPUT_KEY_G, INPUT_KEY_H, INPUT_KEY_I, INPUT_KEY_J, INPUT_KEY_K, INPUT_KEY_L, INPUT_KEY_M, INPUT_KEY_N, INPUT_KEY_O, INPUT_KEY_P, INPUT_KEY_Q, INPUT_KEY_R, INPUT_KEY_S, INPUT_KEY_T, INPUT_KEY_U, INPUT_KEY_V, INPUT_KEY_W, INPUT_KEY_X, INPUT_KEY_Y, INPUT_KEY_Z
    };
    if (key >= 'A' && key <= 'Z') return letters[key - 'A'];
    if (key >= VK_NUMPAD0 && key <= VK_NUMPAD9) return INPUT_KEY_NUMPAD_0 + key - VK_NUMPAD0;
    if (key >= '0' && key <= '9') return INPUT_KEY_DIGIT_0 + key - '0';
    if (key >= VK_F1 && key <= VK_F24) return INPUT_KEY_F1 + key - VK_F1;
    switch (key) {
    case VK_TAB: return INPUT_KEY_TAB;
    case VK_RETURN: return INPUT_KEY_ENTER;
    case VK_SPACE: return INPUT_KEY_SPACE;
    case VK_ESCAPE: return INPUT_KEY_ESCAPE;
    case VK_LEFT: return INPUT_KEY_LEFT;
    case VK_RIGHT: return INPUT_KEY_RIGHT;
    case VK_UP: return INPUT_KEY_ARROW_UP;
    case VK_DOWN: return INPUT_KEY_ARROW_DOWN;
    case VK_HOME: return INPUT_KEY_HOME;
    case VK_END: return INPUT_KEY_END;
    case VK_BACK: return INPUT_KEY_BACKSPACE;
    case VK_DELETE: return INPUT_KEY_DELETE;
    case VK_PRIOR: return INPUT_KEY_PAGE_UP;
    case VK_NEXT: return INPUT_KEY_PAGE_DOWN;
    case VK_INSERT: return INPUT_KEY_INSERT;
    case VK_SNAPSHOT: return INPUT_KEY_PRINT_SCREEN;
    case VK_PAUSE: return INPUT_KEY_PAUSE;
    case VK_CAPITAL: return INPUT_KEY_CAPS_LOCK;
    case VK_NUMLOCK: return INPUT_KEY_NUM_LOCK;
    case VK_SCROLL: return INPUT_KEY_SCROLL_LOCK;
    case VK_OEM_1: return INPUT_KEY_OEM_1;
    case VK_OEM_PLUS: return INPUT_KEY_OEM_PLUS;
    case VK_OEM_COMMA: return INPUT_KEY_OEM_COMMA;
    case VK_OEM_MINUS: return INPUT_KEY_OEM_MINUS;
    case VK_OEM_PERIOD: return INPUT_KEY_OEM_PERIOD;
    case VK_OEM_2: return INPUT_KEY_OEM_2;
    case VK_OEM_3: return INPUT_KEY_OEM_3;
    case VK_OEM_4: return INPUT_KEY_OEM_4;
    case VK_OEM_5: return INPUT_KEY_OEM_5;
    case VK_OEM_6: return INPUT_KEY_OEM_6;
    case VK_OEM_7: return INPUT_KEY_OEM_7;
    case VK_OEM_8: return INPUT_KEY_OEM_8;
    case VK_OEM_102: return INPUT_KEY_OEM_102;
    case VK_MULTIPLY: return INPUT_KEY_NUMPAD_MULTIPLY;
    case VK_ADD: return INPUT_KEY_NUMPAD_ADD;
    case VK_SEPARATOR: return INPUT_KEY_NUMPAD_SEPARATOR;
    case VK_SUBTRACT: return INPUT_KEY_NUMPAD_SUBTRACT;
    case VK_DECIMAL: return INPUT_KEY_NUMPAD_DECIMAL;
    case VK_DIVIDE: return INPUT_KEY_NUMPAD_DIVIDE;
    case 0xc1: return INPUT_KEY_ABNT_C1; // VK_ABNT_C1, Brazilian keyboard slot.
    case VK_APPS: return INPUT_KEY_CONTEXT_MENU;
    default: return INPUT_KEY_NONE;
    }
}

static uint32_t input_key_message(uint32_t key, uint32_t extended) {
    if (key == VK_RETURN && extended) return INPUT_KEY_NUMPAD_ENTER;
    return input_key_code(key);
}
