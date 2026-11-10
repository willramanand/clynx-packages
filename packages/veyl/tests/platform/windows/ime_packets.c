#define WIN32_LEAN_AND_MEAN
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "../../../src/platform/windows/native/input_ime.h"

static int mode, acquired, released;
static uint16_t composition[] = {0x306b, 0xd83d, 0xde00};
static uint16_t result[] = {0x4eee, 0x540d};
static HIMC WINAPI acquire(HWND window) { (void)window; ++acquired; return mode == 1 ? NULL : (HIMC)(uintptr_t)1; }
static BOOL WINAPI release(HWND window, HIMC context) { (void)window; (void)context; ++released; return mode != 7; }
static LONG WINAPI query(HIMC context, DWORD index, LPVOID output, DWORD capacity) {
    (void)context;
    if (index == GCS_CURSORPOS) return mode == 6 ? 2 : 3;
    uint16_t* data = index == GCS_RESULTSTR ? result : composition;
    DWORD bytes = index == GCS_RESULTSTR ? sizeof(result) : sizeof(composition);
    if (!output) {
        if (mode == 2) return IMM_ERROR_GENERAL;
        if (mode == 3) return 3;
        if (mode == 4) return 2 * INPUT_COMPOSITION_LIMIT + 2;
        return (LONG)bytes;
    }
    if (mode == 5) return (LONG)bytes - 2;
    if (capacity != bytes) abort();
    memcpy(output, data, bytes);
    if (mode == 8) ((uint16_t*)output)[0] = 0xdc00;
    return (LONG)bytes;
}
static void require(int value, int code) {
    if (!value) { fprintf(stderr, "IME PACKET CHECK FAILED: %d\n", code); exit(code); }
}
int main(void) {
    InputImeApi api = {acquire, release, query};
    InputEvent events[2] = {0};
    uint32_t count = 0;
    require(input_ime_collect(&api, NULL, GCS_COMPSTR | GCS_CURSORPOS | GCS_RESULTSTR, events, &count), 1);
    require(acquired == 1 && released == 1 && count == 2, 2);
    require(events[0].kind == INPUT_COMPOSITION_COMMIT && events[1].kind == INPUT_COMPOSITION_UPDATE, 3);
    require(events[0].composition.length == 6 && events[1].composition.length == 7 && events[1].composition.caret == 7, 4);
    require(memcmp(events[1].composition.storage, "\xe3\x81\xab\xf0\x9f\x98\x80", 7) == 0, 5);
    for (mode = 1; mode <= 8; ++mode) {
        acquired = released = 0; count = 99; events[0].kind = 999;
        require(!input_ime_collect(&api, NULL, GCS_COMPSTR | GCS_RESULTSTR, events, &count), 10 + mode);
        require(acquired == 1 && released == (mode == 1 ? 0 : 1), 20 + mode);
        require(count == 99 && events[0].kind == 999, 30 + mode);
    }
    CompositionText text = {0};
    uint16_t empty[1] = {0};
    require(input_ime_text(empty, 0, 0, &text) && !text.length, 40);
    uint16_t wide[INPUT_COMPOSITION_LIMIT];
    for (uint32_t i = 0; i < INPUT_COMPOSITION_LIMIT; ++i) wide[i] = 0x4e00;
    text.length = 99;
    require(!input_ime_text(wide, INPUT_COMPOSITION_LIMIT, 0, &text) && text.length == 99, 41);
    require(!input_ime_text(composition, 3, 2, &text), 42);
    puts("Native IME packet checks passed with fake IMM only: scoped cleanup, exact sizes, result/preedit order, strict UTF16/cursors and capacity");
    return 0;
}
