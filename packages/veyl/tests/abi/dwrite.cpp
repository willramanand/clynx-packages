// Independent Windows SDK facts only; all DirectWrite calls live in C3.
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <dwrite.h>
#include <stddef.h>
#include <stdint.h>
extern "C" uint32_t text_c_fact(uint32_t index) {
    static const uint32_t facts[] = {
        sizeof(GUID), sizeof(DWRITE_TEXT_METRICS), sizeof(DWRITE_OVERHANG_METRICS),
        sizeof(DWRITE_GLYPH_RUN), sizeof(DWRITE_MATRIX), sizeof(RECT),
        offsetof(DWRITE_TEXT_METRICS, widthIncludingTrailingWhitespace),
        offsetof(DWRITE_TEXT_METRICS, height), offsetof(DWRITE_TEXT_METRICS, lineCount),
        offsetof(DWRITE_GLYPH_RUN, glyphIndices), offsetof(DWRITE_GLYPH_RUN, glyphAdvances),
        offsetof(DWRITE_GLYPH_RUN, bidiLevel), DWRITE_WORD_WRAPPING_NO_WRAP,
        DWRITE_RENDERING_MODE_NATURAL_SYMMETRIC, DWRITE_TEXTURE_CLEARTYPE_3x1,
        CP_UTF8, MB_ERR_INVALID_CHARS, __uuidof(IDWriteFactory).Data1,
        sizeof(DWRITE_HIT_TEST_METRICS), offsetof(DWRITE_HIT_TEST_METRICS, length),
        offsetof(DWRITE_HIT_TEST_METRICS, left), offsetof(DWRITE_HIT_TEST_METRICS, bidiLevel)
    };
    return index < sizeof(facts)/sizeof(facts[0]) ? facts[index] : UINT32_MAX;
}
