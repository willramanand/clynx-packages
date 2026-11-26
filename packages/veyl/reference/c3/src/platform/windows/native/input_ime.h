#pragma once
// Original bounded IMM query/conversion adapter. The injected table permits
// cleanup and malformed-input checks without calling a user's input method.
#include <windows.h>
#include <imm.h>
#include <math.h>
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

typedef struct {
    const InputImeApi* input;
    BOOL (WINAPI *notify)(HIMC, DWORD, DWORD, DWORD);
    BOOL (WINAPI *candidate)(HIMC, LPCANDIDATEFORM);
    BOOL (WINAPI *associate)(HWND, HIMC, DWORD);
} InputImeUiApi;

static int input_ime_settings_valid(const TextInput* value) {
    if (!value || value->composing > 1 || !isfinite(value->x) || !isfinite(value->y) ||
        !isfinite(value->width) || !isfinite(value->height)) return 0;
    if (!value->target.slot) return !value->target.tree && !value->target.generation &&
        !value->x && !value->y && !value->width && !value->height && !value->composing;
    return value->target.tree && value->target.generation && value->x >= 0 && value->y >= 0 &&
        value->width > 0 && value->height > 0 && value->x + value->width <= 16384 && value->y + value->height <= 16384;
}
static int input_ime_cancel(const InputImeUiApi* api, HWND window) {
    if (!api || !api->input || !api->input->acquire || !api->input->release || !api->notify) return 0;
    HIMC context = api->input->acquire(window);
    if (!context) return 0;
    int valid = api->notify(context, NI_COMPOSITIONSTR, CPS_CANCEL, 0) != 0;
    if (!api->input->release(window, context)) valid = 0;
    return valid;
}
static int input_ime_associate(const InputImeUiApi* api, HWND window, int enabled) {
    return api && api->associate && api->associate(window, NULL, enabled ? IACE_DEFAULT : 0);
}
static int input_ime_position(const InputImeUiApi* api, HWND window, const TextInput* value) {
    if (!input_ime_settings_valid(value) || !value->target.slot || !api || !api->input ||
        !api->input->acquire || !api->input->release || !api->candidate) return 0;
    HIMC context = api->input->acquire(window);
    if (!context) return 0;
    CANDIDATEFORM form = {0};
    form.dwStyle = CFS_EXCLUDE;
    form.rcArea.left = (LONG)floorf(value->x); form.rcArea.top = (LONG)floorf(value->y);
    form.rcArea.right = (LONG)ceilf(value->x + value->width); form.rcArea.bottom = (LONG)ceilf(value->y + value->height);
    form.ptCurrentPos.x = form.rcArea.left; form.ptCurrentPos.y = form.rcArea.bottom;
    int valid = api->candidate(context, &form) != 0;
    if (!api->input->release(window, context)) valid = 0;
    return valid;
}
