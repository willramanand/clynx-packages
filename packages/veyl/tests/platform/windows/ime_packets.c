#define WIN32_LEAN_AND_MEAN
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "../../../src/platform/windows/native/input_ime.h"

static int mode, acquired, released;
static int notified, positioned, associated;
static CANDIDATEFORM candidate_form;
static DWORD association_flags;
static uint16_t composition[] = {0x306b, 0xd83d, 0xde00};
static uint16_t result[] = {0x4eee, 0x540d};
static HIMC WINAPI acquire(HWND window) { (void)window; ++acquired; return mode == 1 ? NULL : (HIMC)(uintptr_t)1; }
static BOOL WINAPI release(HWND window, HIMC context) { (void)window; (void)context; ++released; return mode != 7; }
static BOOL WINAPI notify(HIMC context, DWORD action, DWORD index, DWORD value) {
    (void)context; ++notified;
    if (action != NI_COMPOSITIONSTR || index != CPS_CANCEL || value) abort();
    return mode != 9;
}
static BOOL WINAPI candidate(HIMC context, LPCANDIDATEFORM form) {
    (void)context; ++positioned; candidate_form = *form; return mode != 10;
}
static BOOL WINAPI associate(HWND window, HIMC context, DWORD flags) {
    (void)window; (void)context; ++associated; association_flags = flags; return mode != 11;
}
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
    InputImeUiApi ui = {&api, notify, candidate, associate};
    TextInput settings = {{1, 2, 3}, 10.25f, 20.5f, 1, 18.25f, 1};
    mode = 0; acquired = released = 0;
    require(input_ime_position(&ui, NULL, &settings) && acquired == 1 && released == 1 && positioned == 1, 50);
    require(candidate_form.dwStyle == CFS_EXCLUDE && candidate_form.dwIndex == 0 && candidate_form.rcArea.left == 10 &&
        candidate_form.rcArea.top == 20 && candidate_form.rcArea.right == 12 && candidate_form.rcArea.bottom == 39 && candidate_form.ptCurrentPos.y == 39, 51);
    require(input_ime_cancel(&ui, NULL) && notified == 1 && acquired == 2 && released == 2, 52);
    require(input_ime_associate(&ui, NULL, 1) && associated == 1 && association_flags == IACE_DEFAULT, 53);
    require(input_ime_associate(&ui, NULL, 0) && associated == 2 && association_flags == 0, 54);
    for (mode = 1; mode <= 11; ++mode) {
        if (mode != 1 && mode != 7 && mode != 9 && mode != 10 && mode != 11) continue;
        acquired = released = 0;
        if (mode == 1 || mode == 7 || mode == 10) {
            require(!input_ime_position(&ui, NULL, &settings), 60 + mode);
            require(acquired == 1 && released == (mode == 1 ? 0 : 1), 80 + mode);
        }
        acquired = released = 0;
        if (mode == 1 || mode == 7 || mode == 9) {
            require(!input_ime_cancel(&ui, NULL), 100 + mode);
            require(acquired == 1 && released == (mode == 1 ? 0 : 1), 120 + mode);
        }
        if (mode == 11) require(!input_ime_associate(&ui, NULL, 1), 140);
    }
    mode = 0; acquired = 0; settings.x = NAN;
    require(!input_ime_position(&ui, NULL, &settings) && !acquired, 141);
    settings.x = 16384;
    require(!input_ime_position(&ui, NULL, &settings) && !acquired, 142);
    puts("Native IME checks passed with fake IMM only: packet conversion/order, scoped cancellation/association/candidate positioning, strict bounds and cleanup failures");
    return 0;
}
