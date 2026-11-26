// Small value-only UTF16 assembly used by the Win32 message adapter.
#pragma once
#include <stdint.h>
typedef struct { uint32_t high; } InputTextDecoder;
typedef struct { uint32_t scalars[2], count; } DecodedText;
static inline int input_valid_scalar(uint32_t scalar) {
    return scalar <= 0x10ffff && (scalar < 0xd800 || scalar > 0xdfff);
}
static inline DecodedText input_decode_utf16(InputTextDecoder* decoder, uint32_t unit) {
    DecodedText result = {{0, 0}, 0};
    if (unit >= 0xdc00 && unit <= 0xdfff && decoder->high) {
        result.scalars[result.count++] = 0x10000 + ((decoder->high - 0xd800) << 10) + unit - 0xdc00;
        decoder->high = 0;
        return result;
    }
    if (decoder->high) { result.scalars[result.count++] = 0xfffd; decoder->high = 0; }
    if (unit >= 0xd800 && unit <= 0xdbff) { decoder->high = unit; }
    else { result.scalars[result.count++] = unit <= 0xffff && input_valid_scalar(unit) ? unit : 0xfffd; }
    return result;
}
static inline DecodedText input_decode_scalar(InputTextDecoder* decoder, uint32_t scalar) {
    DecodedText result = {{0, 0}, 0};
    if (decoder->high) result.scalars[result.count++] = 0xfffd;
    decoder->high = 0;
    result.scalars[result.count++] = input_valid_scalar(scalar) ? scalar : 0xfffd;
    return result;
}
