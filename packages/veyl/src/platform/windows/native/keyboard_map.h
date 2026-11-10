#ifndef GPUI_C3_KEYBOARD_MAP_H
#define GPUI_C3_KEYBOARD_MAP_H
// Original C adaptation of selected GPUI Windows keyboard.rs behavior at
// f0d896f2c18a543335eb155f729d36b624695591. No Rust source text copied.
// Capture uses one HKL explicitly, synthetic Shift state and nonmutating flag 5.
#include <string.h>
#include <stdint.h>
enum { KEYBOARD_MAP_LIMIT = 64, KEYBOARD_LABEL_LIMIT = 64, KEYBOARD_MAP_UNITS = 8 };
typedef struct { uint32_t length; char storage[KEYBOARD_LABEL_LIMIT]; } KeyboardLabel;
typedef struct { uint32_t key, flags; KeyboardLabel plain, shifted; } KeyboardEntry;
typedef struct { KeyboardLabel id; uint32_t count; KeyboardEntry entries[KEYBOARD_MAP_LIMIT]; } KeyboardSnapshot;
typedef struct {
    HKL (WINAPI *layout)(DWORD);
    BOOL (WINAPI *name)(LPWSTR);
    UINT (WINAPI *map)(UINT, UINT, HKL);
    int (WINAPI *unicode)(UINT, UINT, const BYTE*, LPWSTR, int, UINT, HKL);
} KeyboardMapApi;
static int keyboard_label_scalar(KeyboardLabel* output, uint32_t scalar) {
    if (scalar < 33 || (scalar >= 127 && scalar <= 159) || scalar == 0x2028 || scalar == 0x2029 ||
        scalar > 0x10ffff || (scalar >= 0xd800 && scalar <= 0xdfff)) return 0;
    uint32_t length = scalar < 0x80 ? 1 : scalar < 0x800 ? 2 : scalar < 0x10000 ? 3 : 4;
    if (length > KEYBOARD_LABEL_LIMIT - output->length) return 0;
    char* bytes = output->storage + output->length;
    if (length == 1) bytes[0] = (char)scalar;
    else {
        for (uint32_t i = length - 1; i; --i) { bytes[i] = (char)(0x80 | (scalar & 63)); scalar >>= 6; }
        bytes[0] = (char)((length == 2 ? 0xc0 : length == 3 ? 0xe0 : 0xf0) | scalar);
    }
    output->length += length; return 1;
}
static int keyboard_layout_id(const KeyboardMapApi* api, KeyboardLabel* output) {
    WCHAR id[KL_NAMELENGTH] = {0};
    if (!api->name(id) || id[KL_NAMELENGTH - 1]) return 0;
    for (uint32_t i = 0; i < KL_NAMELENGTH - 1; ++i) {
        WCHAR value = id[i];
        if (!((value >= '0' && value <= '9') || (value >= 'a' && value <= 'f') || (value >= 'A' && value <= 'F'))) return 0;
        output->storage[i] = (char)value;
    }
    output->length = KL_NAMELENGTH - 1; return 1;
}
static int keyboard_map_capture(const KeyboardMapApi* api, KeyboardSnapshot* output) {
    static const UINT candidates[] = {
        VK_OEM_3, VK_OEM_MINUS, VK_OEM_PLUS, VK_OEM_4, VK_OEM_5, VK_OEM_6,
        VK_OEM_1, VK_OEM_7, VK_OEM_COMMA, VK_OEM_PERIOD, VK_OEM_2, VK_OEM_102,
        VK_OEM_8, 0xc1, '0', '1', '2', '3', '4', '5', '6', '7', '8', '9'
    };
    if (!api || !output || !api->layout || !api->name || !api->map || !api->unicode) return 0;
    HKL layout = api->layout(0);
    if (!layout) return 0;
    KeyboardSnapshot result = {0};
    if (!keyboard_layout_id(api, &result.id) || api->layout(0) != layout) return 0;
    for (uint32_t i = 0; i < sizeof(candidates) / sizeof(candidates[0]); ++i) {
        UINT vk = candidates[i];
        KeyboardEntry* entry = &result.entries[result.count++];
        entry->key = input_key_code(vk);
        if (!entry->key) return 0;
        UINT value = api->map(vk, MAPVK_VK_TO_CHAR, layout);
        if (value) {
            if (value & 0x80000000u) entry->flags |= 1;
            uint32_t scalar = value & 0xffff;
            if (scalar >= 'A' && scalar <= 'Z') scalar += 'a' - 'A';
            if (!keyboard_label_scalar(&entry->plain, scalar)) return 0;
        }
        UINT scan = api->map(vk, MAPVK_VK_TO_VSC, layout);
        if (!scan) continue;
        BYTE state[256] = {0}; state[VK_SHIFT] = 0x80;
        WCHAR units[KEYBOARD_MAP_UNITS] = {0};
        int count = api->unicode(vk, scan, state, units, KEYBOARD_MAP_UNITS, 5, layout);
        if (count < -KEYBOARD_MAP_UNITS || count > KEYBOARD_MAP_UNITS) return 0;
        if (count < 0) { count = -count; entry->flags |= 2; }
        for (int j = 0; j < count; ++j) {
            uint32_t scalar = units[j];
            if (scalar >= 0xd800 && scalar <= 0xdbff) {
                if (++j == count || units[j] < 0xdc00 || units[j] > 0xdfff) return 0;
                scalar = 0x10000 + ((scalar - 0xd800) << 10) + units[j] - 0xdc00;
            } else if (scalar >= 0xdc00 && scalar <= 0xdfff) return 0;
            if (!keyboard_label_scalar(&entry->shifted, scalar)) return 0;
        }
    }
    KeyboardLabel final_id = {0};
    if (api->layout(0) != layout || !keyboard_layout_id(api, &final_id) || api->layout(0) != layout ||
        final_id.length != result.id.length || memcmp(final_id.storage, result.id.storage, result.id.length)) return 0;
    *output = result; return 1;
}
#endif
