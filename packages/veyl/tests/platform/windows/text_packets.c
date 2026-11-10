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
    require(input_key_code(0xffffffff) == INPUT_KEY_NONE && input_key_code(VK_PROCESSKEY) == INPUT_KEY_NONE && input_key_code(VK_OEM_1) == INPUT_KEY_NONE);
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
