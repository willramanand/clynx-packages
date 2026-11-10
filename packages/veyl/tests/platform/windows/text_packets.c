// Pure native decoder regression. No window or input injection.
#include "../../../src/platform/windows/native/input_text.h"
#include <stdio.h>
#include <stdlib.h>
static void require(int condition) { if (!condition) exit(1); }
int main(void) {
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
    puts("Native text decoder passed: surrogate pairs, malformed replacement, reset boundaries, UTF32 scalar validation");
    return 0;
}
