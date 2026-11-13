#ifndef GPUI_C3_INPUT_KEY_TEXT_H
#define GPUI_C3_INPUT_KEY_TEXT_H
// Original C adaptation of selected GPUI Windows key-preview behavior. Reference:
// Zed f0d896f2c18a543335eb155f729d36b624695591, gpui_windows/src/events.rs.
// No Rust implementation text copied. ToUnicodeEx flag 4 leaves native dead-key
// state unchanged; TranslateMessage runs later only for an unconsumed key.
#include <string.h>
typedef struct {
    BOOL (WINAPI *keyboard_state)(PBYTE);
    HKL (WINAPI *layout)(DWORD);
    int (WINAPI *unicode)(UINT, UINT, const BYTE*, LPWSTR, int, UINT, HKL);
} InputKeyTextApi;
enum { INPUT_KEY_UNITS = 64 };
static int input_key_utf8(KeyText* output, uint32_t scalar) {
    if (scalar > 0x10ffff || (scalar >= 0xd800 && scalar <= 0xdfff)) return 0;
    if (scalar < 32 || (scalar >= 127 && scalar <= 159) || scalar == 0x2028 || scalar == 0x2029) return 1;
    uint32_t length = scalar < 0x80 ? 1 : scalar < 0x800 ? 2 : scalar < 0x10000 ? 3 : 4;
    if (length > INPUT_KEY_TEXT_LIMIT - output->length) return 0;
    char* bytes = output->storage + output->length;
    if (length == 1) bytes[0] = (char)scalar;
    else {
        for (uint32_t i = length - 1; i; --i) { bytes[i] = (char)(0x80 | (scalar & 63)); scalar >>= 6; }
        bytes[0] = (char)((length == 2 ? 0xc0 : length == 3 ? 0xe0 : 0xf0) | scalar);
    }
    output->length += length; return 1;
}
static int input_key_preview(const InputKeyTextApi* api, UINT vk, UINT scan, int dead_pending, KeyText* output, int* dead) {
    BYTE state[256];
    if (!api->keyboard_state(state)) return 0;
    HKL layout = api->layout(0);
    if (!layout) return 0;
    WCHAR units[INPUT_KEY_UNITS] = {0};
    int count = api->unicode(vk, scan, state, units, INPUT_KEY_UNITS, 4, layout);
    if (count < -INPUT_KEY_UNITS || count > INPUT_KEY_UNITS) return 0;
    // A successful empty translation still proves this owned key was previewed.
    // Pinned events.rs keeps its logical key when process_key returns no text.
    KeyText result = {.mode = INPUT_KEY_TEXT_PREVIEW};
    int prefer = count < 0 || dead_pending;
    int length = count < 0 ? -count : count;
    for (int i = 0; i < length; ++i) {
        uint32_t scalar = units[i];
        if (scalar >= 0xd800 && scalar <= 0xdbff) {
            if (++i == length || units[i] < 0xdc00 || units[i] > 0xdfff) return 0;
            scalar = 0x10000 + ((scalar - 0xd800) << 10) + units[i] - 0xdc00;
        } else if (scalar >= 0xdc00 && scalar <= 0xdfff) return 0;
        if (!input_key_utf8(&result, scalar)) return 0;
    }
    if (count > 0 && result.length && (state[VK_CONTROL] & 0x80 || state[VK_MENU] & 0x80 || state[VK_LWIN] & 0x80 || state[VK_RWIN] & 0x80)) {
        BYTE plain[256]; memcpy(plain, state, sizeof(plain));
        plain[VK_CONTROL] = plain[VK_LCONTROL] = plain[VK_RCONTROL] = 0;
        plain[VK_MENU] = plain[VK_LMENU] = plain[VK_RMENU] = 0;
        plain[VK_LWIN] = plain[VK_RWIN] = 0;
        WCHAR unmodified[INPUT_KEY_UNITS] = {0};
        int plain_count = api->unicode(vk, scan, plain, unmodified, INPUT_KEY_UNITS, 4, layout);
        if (plain_count < -INPUT_KEY_UNITS || plain_count > INPUT_KEY_UNITS) return 0;
        if (plain_count != count || memcmp(units, unmodified, (size_t)length * sizeof(WCHAR))) prefer = 1;
    }
    if (prefer) result.mode = INPUT_KEY_TEXT_PREFER_CHARACTER;
    *output = result; *dead = count < 0; return 1;
}
#endif
