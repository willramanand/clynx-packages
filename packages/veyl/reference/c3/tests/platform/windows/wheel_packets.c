// Fake coordinate service only; no windows, messages, input or clipboard use.
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "../../../src/platform/windows/native/input_wheel.h"
static int calls, fails;
static LONG expected_x, expected_y;
static void require(int value, int code) {
    if (!value) { fprintf(stderr, "WHEEL PACKET CHECK FAILED: %d\n", code); exit(code); }
}
static BOOL WINAPI fake_to_client(HWND window, LPPOINT point) {
    require(window == (HWND)(uintptr_t)0x1234 && point, 1);
    require(point->x == expected_x && point->y == expected_y, 2);
    ++calls;
    if (fails) { point->x = 999; point->y = 888; return FALSE; }
    point->x += 210; point->y += 320; return TRUE;
}
int main(void) {
    _Static_assert(INPUT_WHEEL == 4 && INPUT_MODIFIERS_SYNC == 19 && INPUT_WHEEL_HORIZONTAL == 20, "Append event ID");
    InputEvent events[4];
    const UINT messages[4] = {WM_MOUSEWHEEL, WM_MOUSEHWHEEL, WM_MOUSEHWHEEL, WM_MOUSEWHEEL};
    const short deltas[4] = {30, -60, 120, -30};
    for (int i = 0; i < 4; ++i) {
        expected_x = -200 + i; expected_y = -300 - i;
        require(input_wheel_event(&fake_to_client, (HWND)(uintptr_t)0x1234, messages[i],
            MAKEWPARAM(0, (WORD)deltas[i]), MAKELPARAM((WORD)expected_x, (WORD)expected_y),
            INPUT_CONTROL | INPUT_SUPER, &events[i]), 3);
        require(events[i].x == 10.0f + (float)i && events[i].y == 20.0f - (float)i &&
            events[i].delta == (float)deltas[i] / 120.0f &&
            events[i].kind == (uint32_t)(messages[i] == WM_MOUSEHWHEEL ? INPUT_WHEEL_HORIZONTAL : INPUT_WHEEL), 4);
        require(events[i].modifiers == (INPUT_CONTROL | INPUT_SUPER) && !events[i].key && !events[i].scalar &&
            !events[i].key_ticket.window && !events[i].key_text.mode, 5);
    }
    InputEvent saved = events[3]; int before = calls;
    require(!input_wheel_event(NULL, NULL, WM_MOUSEHWHEEL, 0, 0, 0, &events[3]) && calls == before, 6);
    require(!input_wheel_event(&fake_to_client, NULL, WM_MOUSEHWHEEL, 0, 0, 0, NULL) && calls == before, 7);
    require(!input_wheel_event(&fake_to_client, NULL, WM_MOUSEMOVE, 0, 0, 0, &events[3]) && calls == before, 8);
    require(!input_wheel_event(&fake_to_client, NULL, WM_MOUSEHWHEEL, 0, 0, 32, &events[3]) && calls == before, 9);
    fails = 1;
    require(!input_wheel_event(&fake_to_client, (HWND)(uintptr_t)0x1234, WM_MOUSEHWHEEL, 0,
        MAKELPARAM((WORD)expected_x, (WORD)expected_y), 0, &events[3]), 10);
    require(calls == before + 1 && !memcmp(&saved, &events[3], sizeof(saved)), 11);
    fprintf(stderr, "Native wheel packet checks passed with fake APIs: vertical/horizontal IDs, signed screen/client positions, fractional detents, modifiers, no text/ticket and atomic failures\n");
    return 0;
}
