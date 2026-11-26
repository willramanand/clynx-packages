// Deterministic preview checks; no real keyboard state, windows or input changes.
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include "../../../src/platform/windows/native/window.h"
#include "../../../src/platform/windows/native/input_key_text.h"
static BYTE keyboard[256];
static WCHAR actual[INPUT_KEY_UNITS], plain[INPUT_KEY_UNITS];
static int actual_count, plain_count, calls, fail_state, fail_layout;
static void require(int value, int code) {
    if (!value) { fprintf(stderr, "KEY TEXT CHECK FAILED: %d\n", code); exit(code); }
}
static BOOL WINAPI fake_state(PBYTE output) { memcpy(output, keyboard, sizeof(keyboard)); return !fail_state; }
static HKL WINAPI fake_layout(DWORD thread) { require(thread == 0, 1); return fail_layout ? NULL : (HKL)(uintptr_t)1; }
static int WINAPI fake_unicode(UINT vk, UINT scan, const BYTE* state, LPWSTR output, int capacity, UINT flags, HKL layout) {
    require(vk == 'A' && scan == 30 && capacity == INPUT_KEY_UNITS && flags == 4 && layout == (HKL)(uintptr_t)1, 2);
    int unmodified = calls++ > 0;
    if (unmodified) {
        require(!state[VK_CONTROL] && !state[VK_LCONTROL] && !state[VK_RCONTROL] && !state[VK_MENU] &&
            !state[VK_LMENU] && !state[VK_RMENU] && !state[VK_LWIN] && !state[VK_RWIN], 3);
        require(state[VK_SHIFT] == keyboard[VK_SHIFT] && state[VK_CAPITAL] == keyboard[VK_CAPITAL], 4);
    }
    memcpy(output, unmodified ? plain : actual, sizeof(actual));
    return unmodified ? plain_count : actual_count;
}
static const InputKeyTextApi api = {fake_state, fake_layout, fake_unicode};
static void reset(void) {
    memset(keyboard, 0, sizeof(keyboard)); memset(actual, 0, sizeof(actual)); memset(plain, 0, sizeof(plain));
    actual_count = plain_count = calls = fail_state = fail_layout = 0;
}
static KeyText preview(int pending_dead, int* dead) {
    KeyText result = {0}; calls = 0;
    require(input_key_preview(&api, 'A', 30, pending_dead, &result, dead), 5); return result;
}
int main(void) {
    int dead = 0;
    reset(); actual[0] = 'a'; actual_count = 1;
    KeyText result = preview(0, &dead);
    require(result.mode == INPUT_KEY_TEXT_PREVIEW && result.length == 1 && result.storage[0] == 'a' && !dead && calls == 1, 6);
    reset(); actual[0] = 0x03b1; actual[1] = 0xd83d; actual[2] = 0xde00; actual_count = 3;
    result = preview(0, &dead);
    const unsigned char expected[] = {0xce, 0xb1, 0xf0, 0x9f, 0x98, 0x80};
    require(result.length == sizeof(expected) && !memcmp(result.storage, expected, sizeof(expected)), 7);
    reset(); actual[0] = 1; actual_count = 1; keyboard[VK_CONTROL] = 0x80;
    result = preview(0, &dead);
    require(result.mode == INPUT_KEY_TEXT_PREVIEW && !result.length && calls == 1, 8);
    reset(); actual[0] = '^'; actual_count = -1;
    result = preview(0, &dead);
    require(result.mode == INPUT_KEY_TEXT_PREFER_CHARACTER && result.length == 1 && dead, 9);
    reset(); actual[0] = 0x00e9; actual_count = 1;
    result = preview(1, &dead);
    require(result.mode == INPUT_KEY_TEXT_PREFER_CHARACTER && result.length == 2 && !dead, 10);
    reset(); keyboard[VK_CONTROL] = keyboard[VK_LCONTROL] = keyboard[VK_MENU] = keyboard[VK_RMENU] = 0x80;
    keyboard[VK_SHIFT] = 0x80; keyboard[VK_CAPITAL] = 1;
    actual[0] = '@'; plain[0] = 'A'; actual_count = plain_count = 1;
    result = preview(0, &dead);
    require(result.mode == INPUT_KEY_TEXT_PREFER_CHARACTER && result.storage[0] == '@' && calls == 2, 11);
    plain[0] = '@'; result = preview(0, &dead);
    require(result.mode == INPUT_KEY_TEXT_PREVIEW && calls == 2, 12);
    reset(); result = preview(0, &dead);
    require(result.mode == INPUT_KEY_TEXT_PREVIEW && !result.length && !dead && calls == 1, 13);
    // Successful no-text Ctrl digits retain preview evidence for logical routing.
    keyboard[VK_CONTROL] = keyboard[VK_LCONTROL] = 0x80; result = preview(0, &dead);
    require(result.mode == INPUT_KEY_TEXT_PREVIEW && !result.length && !dead && calls == 1, 16);
    result = preview(1, &dead);
    require(result.mode == INPUT_KEY_TEXT_PREFER_CHARACTER && !result.length && !dead, 17);
    reset(); for (int i = 0; i < INPUT_KEY_UNITS; ++i) actual[i] = 0x4e16;
    actual_count = INPUT_KEY_UNITS; result = preview(0, &dead);
    require(result.length == INPUT_KEY_UNITS * 3 && !dead, 14);
    for (int failure = 0; failure < 7; ++failure) {
        reset(); result.mode = 99; result.length = 77; dead = 42;
        if (failure == 0) fail_state = 1;
        if (failure == 1) fail_layout = 1;
        if (failure == 2) actual_count = INPUT_KEY_UNITS + 1;
        if (failure == 3) actual_count = -INPUT_KEY_UNITS - 1;
        if (failure == 4) { actual_count = 1; actual[0] = 0xd83d; }
        if (failure == 5) { actual_count = 1; actual[0] = 0xdc00; }
        if (failure == 6) { actual_count = 1; actual[0] = '@'; keyboard[VK_CONTROL] = 0x80; plain_count = -INPUT_KEY_UNITS - 1; }
        require(!input_key_preview(&api, 'A', 30, 0, &result, &dead) && result.mode == 99 && result.length == 77 && dead == 42, 15);
    }
    fprintf(stderr, "Native key preview checks passed with fake APIs: nonmutating flag, UTF16/UTF8, dead/character preference, modifier comparison, bounds and atomic failures\n");
    return 0;
}
