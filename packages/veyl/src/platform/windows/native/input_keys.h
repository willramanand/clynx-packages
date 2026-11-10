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
    default: return INPUT_KEY_NONE;
    }
}
