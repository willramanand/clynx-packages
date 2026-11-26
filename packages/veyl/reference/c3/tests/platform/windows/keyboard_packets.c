// Fake native layout capture. Does not inspect or change the user's keyboard.
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include "../../../src/platform/windows/native/input_keys.h"
#include "../../../src/platform/windows/native/keyboard_map.h"
static int failure, layout_calls, name_calls, translations;
static void require(int value, int code) {
    if (!value) { fprintf(stderr, "KEYBOARD SNAPSHOT CHECK FAILED: %d\n", code); exit(code); }
}
static HKL WINAPI fake_layout(DWORD thread) {
    require(thread == 0, 1); ++layout_calls;
    if (failure == 1) return NULL;
    return (HKL)(uintptr_t)(failure == 2 && layout_calls > 2 ? 2 : 1);
}
static BOOL WINAPI fake_name(LPWSTR output) {
    ++name_calls;
    memcpy(output, L"00000409", KL_NAMELENGTH * sizeof(WCHAR));
    if (failure == 3) return FALSE;
    if (failure == 4 && name_calls > 1) output[7] = 'c';
    if (failure == 5) output[7] = 0;
    if (failure == 6) output[8] = 'x';
    if (failure == 7) output[0] = 'g';
    return TRUE;
}
static UINT WINAPI fake_map(UINT vk, UINT type, HKL layout) {
    require(layout == (HKL)(uintptr_t)1, 2);
    require(type == MAPVK_VK_TO_CHAR || type == MAPVK_VK_TO_VSC, 3);
    if (type == MAPVK_VK_TO_VSC) return vk == VK_OEM_8 ? 0 : vk + 100;
    if (vk == '2') return 0xe9; // French-style logical label on named digit.
    if (vk == VK_OEM_3) return 0x80000000u | '^';
    if (vk == VK_OEM_1) return 'A'; // ASCII-only case folding.
    if (vk == 0xc1) return '/';
    if (vk == '3' && failure == 8) return 0xd800;
    if (vk == '3' && failure == 9) return 0x80000000u;
    if (vk == '3' && failure == 10) return '\n';
    if (vk >= '0' && vk <= '9') return vk;
    return 0;
}
static int WINAPI fake_unicode(UINT vk, UINT scan, const BYTE* state, LPWSTR output, int capacity, UINT flags, HKL layout) {
    require(scan == vk + 100 && capacity == KEYBOARD_MAP_UNITS && flags == 5 && layout == (HKL)(uintptr_t)1, 4);
    for (int i = 0; i < 256; ++i) require(state[i] == (i == VK_SHIFT ? 0x80 : 0), 5);
    ++translations;
    if (vk == '2') { output[0] = '2'; return 1; }
    if (vk == VK_OEM_3) { output[0] = 0xa8; return -1; }
    if (vk == VK_OEM_1) { output[0] = 0xd83d; output[1] = 0xde00; output[2] = 'x'; return 3; }
    if (vk == '3') {
        if (failure == 11) return KEYBOARD_MAP_UNITS + 1;
        if (failure == 12) return -KEYBOARD_MAP_UNITS - 1;
        if (failure == 13) { output[0] = 0xd800; return 1; }
        if (failure == 14) { output[0] = 0xdc00; return 1; }
        if (failure == 15) { output[0] = 0xd800; output[1] = 'a'; return 2; }
        if (failure == 16) { output[0] = '\n'; return 1; }
    }
    return 0;
}
static const KeyboardMapApi api = {fake_layout, fake_name, fake_map, fake_unicode};
int main(void) {
    KeyboardSnapshot result = {0};
    require(input_key_message(0xc1, 0) == INPUT_KEY_ABNT_C1, 6);
    require(keyboard_map_capture(&api, &result) && result.count == 24 && result.id.length == 8, 7);
    require(!memcmp(result.id.storage, "00000409", 8) && translations == 23, 8);
    require(result.entries[0].flags == 3 && result.entries[0].plain.storage[0] == '^' &&
        result.entries[0].shifted.length == 2 && (unsigned char)result.entries[0].shifted.storage[0] == 0xc2, 9);
    require(result.entries[6].plain.storage[0] == 'a' && result.entries[6].shifted.length == 5 &&
        !memcmp(result.entries[6].shifted.storage, "\xf0\x9f\x98\x80x", 5), 10);
    require(result.entries[13].key == INPUT_KEY_ABNT_C1 && result.entries[13].plain.storage[0] == '/', 11);
    require(result.entries[16].key == INPUT_KEY_DIGIT_2 && result.entries[16].plain.length == 2 &&
        result.entries[16].shifted.storage[0] == '2', 12);
    require(!result.entries[12].plain.length && !result.entries[12].shifted.length, 13);
    for (failure = 1; failure <= 16; ++failure) {
        layout_calls = name_calls = translations = 0;
        KeyboardSnapshot before = result;
        require(!keyboard_map_capture(&api, &result) && !memcmp(&before, &result, sizeof(result)), 14);
    }
    require(!keyboard_map_capture(NULL, &result) && !keyboard_map_capture(&api, NULL), 15);
    KeyboardMapApi incomplete = api; incomplete.unicode = NULL;
    require(!keyboard_map_capture(&incomplete, &result), 16);
    fprintf(stderr, "Native keyboard snapshot checks passed with fake APIs: 24 candidates, explicit HKL/nonmutating Shift, dead/Unicode labels, layout races, malformed bounds and atomic failures\n");
    return 0;
}
