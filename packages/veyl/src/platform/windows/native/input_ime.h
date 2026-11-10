#pragma once
// Original bounded IMM query/conversion adapter. The injected table permits
// cleanup and malformed-input checks without calling a user's input method.
#include <windows.h>
#include <imm.h>
#include "window.h"

typedef struct {
    HIMC (WINAPI *acquire)(HWND);
    BOOL (WINAPI *release)(HWND, HIMC);
    LONG (WINAPI *query)(HIMC, DWORD, LPVOID, DWORD);
} InputImeApi;

static int input_ime_text(const uint16_t* wide, uint32_t units, uint32_t cursor, CompositionText* output) {
    if (!wide || !output || units > INPUT_COMPOSITION_LIMIT || cursor > units) return 0;
    CompositionText result = {0};
    uint32_t i = 0;
    while (i < units) {
        if (i == cursor) result.anchor = result.caret = result.length;
        uint32_t scalar = wide[i++];
        if (scalar >= 0xd800 && scalar <= 0xdbff) {
            if (i == cursor || i == units || wide[i] < 0xdc00 || wide[i] > 0xdfff) return 0;
            scalar = 0x10000 + ((scalar - 0xd800) << 10) + (wide[i++] - 0xdc00);
        } else if (scalar >= 0xdc00 && scalar <= 0xdfff) return 0;
        uint32_t length = scalar < 0x80 ? 1U : scalar < 0x800 ? 2U : scalar < 0x10000 ? 3U : 4U;
        if (length > INPUT_COMPOSITION_LIMIT - result.length) return 0;
        if (length == 1) result.storage[result.length] = (char)scalar;
        else {
            for (uint32_t j = length - 1; j > 0; --j) {
                result.storage[result.length + j] = (char)(0x80 | (scalar & 63)); scalar >>= 6;
            }
            result.storage[result.length] = (char)((length == 2 ? 0xc0 : length == 3 ? 0xe0 : 0xf0) | scalar);
        }
        result.length += length;
    }
    if (cursor == units) result.anchor = result.caret = result.length;
    *output = result;
    return 1;
}

static int input_ime_string(const InputImeApi* api, HIMC context, DWORD index, InputEvent* output) {
    LONG bytes = api->query(context, index, NULL, 0);
    uint16_t wide[INPUT_COMPOSITION_LIMIT] = {0};
    if (bytes < 0 || (bytes & 1) || (uint32_t)bytes > sizeof(wide)) return 0;
    if (bytes && api->query(context, index, wide, (DWORD)bytes) != bytes) return 0;
    uint32_t units = (uint32_t)bytes / 2;
    LONG cursor = index == GCS_COMPSTR ? api->query(context, GCS_CURSORPOS, NULL, 0) : (LONG)units;
    if (cursor < 0) return 0;
    output->kind = index == GCS_COMPSTR ? INPUT_COMPOSITION_UPDATE : INPUT_COMPOSITION_COMMIT;
    return input_ime_text(wide, units, (uint32_t)cursor, &output->composition);
}

static int input_ime_collect(const InputImeApi* api, HWND window, DWORD flags, InputEvent* output, uint32_t* count) {
    if (!api || !api->acquire || !api->release || !api->query || !output || !count) return 0;
    HIMC context = api->acquire(window);
    if (!context) return 0;
    InputEvent result[2] = {0};
    uint32_t length = 0;
    int valid = 1;
    // A result may be accompanied by the next composition in the same message.
    if (flags & GCS_RESULTSTR) valid = input_ime_string(api, context, GCS_RESULTSTR, &result[length++]);
    if (valid && (flags & (GCS_COMPSTR | GCS_CURSORPOS))) valid = input_ime_string(api, context, GCS_COMPSTR, &result[length++]);
    if (!api->release(window, context)) valid = 0;
    if (!valid) return 0;
    for (uint32_t i = 0; i < length; ++i) output[i] = result[i];
    *count = length;
    return 1;
}
