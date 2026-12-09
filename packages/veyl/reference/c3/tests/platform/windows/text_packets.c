// Pure native decoder regression. No window or input injection.
#include "../../../src/platform/windows/native/input_text.h"
#include "../../../src/platform/windows/native/input_keys.h"
#include <stdio.h>
#include <stdlib.h>
static void require(int condition) { if (!condition) exit(1); }
int main(void) {
    require(input_key_code('B') == INPUT_KEY_B && input_key_code('Q') == INPUT_KEY_Q && input_key_code('W') == INPUT_KEY_W);
    require(input_key_code('0') == INPUT_KEY_DIGIT_0 && input_key_code('9') == INPUT_KEY_DIGIT_9);
    for (uint32_t key = VK_F1; key <= VK_F24; ++key) require(input_key_code(key) == INPUT_KEY_F1 + key - VK_F1);
    require(input_key_code(VK_UP) == INPUT_KEY_ARROW_UP && input_key_code(VK_NEXT) == INPUT_KEY_PAGE_DOWN && input_key_code(VK_INSERT) == INPUT_KEY_INSERT);
    require(input_key_code(VK_NUMLOCK) == INPUT_KEY_NUM_LOCK && input_key_code(VK_SNAPSHOT) == INPUT_KEY_PRINT_SCREEN);
    require(input_key_code(0xffffffff) == INPUT_KEY_NONE && input_key_code(VK_PROCESSKEY) == INPUT_KEY_NONE);
    for (uint32_t key = VK_NUMPAD0; key <= VK_NUMPAD9; ++key) require(input_key_code(key) == INPUT_KEY_NUMPAD_0 + key - VK_NUMPAD0);
    require(input_key_message(VK_RETURN, 0) == INPUT_KEY_ENTER && input_key_message(VK_RETURN, 1) == INPUT_KEY_NUMPAD_ENTER);
    require(input_key_code(VK_OEM_1) == INPUT_KEY_OEM_1 && input_key_code(VK_OEM_102) == INPUT_KEY_OEM_102);
    const uint32_t oem_vk[] = { VK_OEM_1, VK_OEM_PLUS, VK_OEM_COMMA, VK_OEM_MINUS, VK_OEM_PERIOD, VK_OEM_2, VK_OEM_3,
        VK_OEM_4, VK_OEM_5, VK_OEM_6, VK_OEM_7, VK_OEM_8, VK_OEM_102 };
    const uint32_t oem_expected[] = { INPUT_KEY_OEM_1, INPUT_KEY_OEM_PLUS, INPUT_KEY_OEM_COMMA, INPUT_KEY_OEM_MINUS,
        INPUT_KEY_OEM_PERIOD, INPUT_KEY_OEM_2, INPUT_KEY_OEM_3, INPUT_KEY_OEM_4, INPUT_KEY_OEM_5, INPUT_KEY_OEM_6,
        INPUT_KEY_OEM_7, INPUT_KEY_OEM_8, INPUT_KEY_OEM_102 };
    for (unsigned i = 0; i < sizeof(oem_vk) / sizeof(oem_vk[0]); ++i) require(input_key_code(oem_vk[i]) == oem_expected[i]);
    const uint32_t pad_vk[] = { VK_MULTIPLY, VK_ADD, VK_SEPARATOR, VK_SUBTRACT, VK_DECIMAL, VK_DIVIDE };
    const uint32_t pad_expected[] = { INPUT_KEY_NUMPAD_MULTIPLY, INPUT_KEY_NUMPAD_ADD, INPUT_KEY_NUMPAD_SEPARATOR,
        INPUT_KEY_NUMPAD_SUBTRACT, INPUT_KEY_NUMPAD_DECIMAL, INPUT_KEY_NUMPAD_DIVIDE };
    for (unsigned i = 0; i < sizeof(pad_vk) / sizeof(pad_vk[0]); ++i) require(input_key_code(pad_vk[i]) == pad_expected[i]);
    require(input_key_code(VK_DECIMAL) == INPUT_KEY_NUMPAD_DECIMAL && input_key_code(VK_APPS) == INPUT_KEY_CONTEXT_MENU);
    require(input_key_code(VK_SHIFT) == INPUT_KEY_NONE); // Modifier-change transport remains separate.
    InputTextDecoder state = {0};
    DecodedText result = input_decode_utf16(&state, 'A');
    require(result.count == 1 && result.scalars[0] == 'A');
    result = input_decode_utf16(&state, 0xd83d); require(result.count == 0);
    result = input_decode_utf16(&state, 0xde00); require(result.count == 1 && result.scalars[0] == 0x1f600 && !state.high);
    result = input_decode_utf16(&state, 0xdc00); require(result.count == 1 && result.scalars[0] == 0xfffd);
    (void)input_decode_utf16(&state, 0xd800);
    result = input_decode_utf16(&state, 'B'); require(result.count == 2 && result.scalars[0] == 0xfffd && result.scalars[1] == 'B');
    (void)input_decode_utf16(&state, 0xd800);
    result = input_decode_utf16(&state, 0xdbff); require(result.count == 1 && result.scalars[0] == 0xfffd);
    result = input_decode_utf16(&state, 0xdfff); require(result.count == 1 && result.scalars[0] == 0x10ffff);
    (void)input_decode_utf16(&state, 0xd83d); state.high = 0;
    result = input_decode_utf16(&state, 0xde00); require(result.count == 1 && result.scalars[0] == 0xfffd);
    result = input_decode_scalar(&state, 0x110000); require(result.count == 1 && result.scalars[0] == 0xfffd);
    result = input_decode_scalar(&state, 0x1f600); require(result.count == 1 && result.scalars[0] == 0x1f600);
    puts("Native key/text checks passed: named key mapping/ranges, surrogate pairs, malformed replacement, reset boundaries, UTF32 scalar validation");
    return 0;
}
