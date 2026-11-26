// Verify real Win32 queue order/positions, key repeat, lifecycle and overflow.
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <imm.h>
#include <stdio.h>
#include <stdlib.h>
#include "../../../src/platform/windows/native/window.h"

static void require(int condition, int code) {
    if (!condition) { fprintf(stderr, "INPUT CHECK FAILED: %d\n", code); exit(code); }
}
static KeyTicket retired_ticket;
static uint32_t select_events(const Input* input, InputEvent* events, uint32_t first, uint32_t last) {
    uint32_t count = 0;
    for (uint32_t i = 0; i < input->count; ++i)
        if (input->events[i].kind >= first && input->events[i].kind <= last) events[count++] = input->events[i];
    return count;
}
static int poll_with_decisions(NativeWindow* window, int wait, uint32_t timeout, Input* input) {
    Input* combined = calloc(1, sizeof(*combined)); require(combined != NULL, 97);
    int status = platform_window_poll_timeout(window, wait, timeout, input);
    while (status > 0) {
        require(input->count <= INPUT_CAPACITY - combined->count, 98);
        combined->width = input->width; combined->height = input->height;
        combined->mouse_x = input->mouse_x; combined->mouse_y = input->mouse_y;
        combined->down = input->down; combined->focused = input->focused; combined->dirty |= input->dirty;
        int decided = 0;
        for (uint32_t i = 0; i < input->count; ++i) {
            combined->events[combined->count++] = input->events[i];
            KeyTicket key = input->events[i].key_ticket;
            if (key.sequence) { require(platform_window_key_decision(window, key.window, key.sequence, 0) == 1, 96); decided = 1; }
        }
        if (!decided) break;
        status = platform_window_poll_timeout(window, 0, 0, input);
    }
    if (status > 0) *input = *combined;
    free(combined);
    return status;
}
static void key_protocol(NativeWindow* window, HWND hwnd, Input* input, InputEvent* events) {
    require(platform_key_text_supported(), 100); // Executed host requires the preview contract.
    for (int i = 0; i < 4; ++i) require(poll_with_decisions(window, 0, 0, input) == 1, 101);
    require(PostMessageW(hwnd, WM_KEYDOWN, 'A', 1), 102);
    require(PostMessageW(hwnd, WM_CHAR, '!', 1), 103);
    require(PostMessageW(hwnd, WM_KEYDOWN, 'B', 1), 104);
    require(platform_window_poll_timeout(window, 0, 0, input) == 1 && select_events(input, events, INPUT_KEY_DOWN, INPUT_KEY_DOWN) == 1, 105);
    KeyTicket first = events[0].key_ticket;
    retired_ticket = first;
    require(first.window && first.sequence && events[0].key == INPUT_KEY_A && events[0].key_text.length, 106);
    require(platform_window_poll_timeout(window, 0, 0, input) == -3, 107);
    require(platform_window_key_decision(window, first.window + 1, first.sequence, 1) == 0, 108);
    require(platform_window_key_decision(window, first.window, first.sequence, 2) == 0, 109);
    require(platform_window_key_decision(window, first.window, first.sequence, 1) == 1, 110);
    require(platform_window_key_decision(window, first.window, first.sequence, 1) == 0, 111);
    require(platform_window_poll_timeout(window, 0, 0, input) == 1 && select_events(input, events, INPUT_TEXT, INPUT_TEXT) == 1 && events[0].scalar == '!', 112);
    require(select_events(input, events, INPUT_KEY_DOWN, INPUT_KEY_DOWN) == 1 && events[0].key == INPUT_KEY_B, 113);
    KeyTicket second = events[0].key_ticket;
    require(second.window == first.window && second.sequence > first.sequence, 114);
    require(platform_window_key_decision(window, first.window, first.sequence, 0) == 0, 115);
    require(platform_window_key_decision(window, second.window, second.sequence, 0) == 1, 116);
    require(platform_window_poll_timeout(window, 0, 0, input) == 1 && select_events(input, events, INPUT_TEXT, INPUT_TEXT) == 1 &&
        (events[0].scalar == 'b' || events[0].scalar == 'B'), 117);
    // No A text was translated; unrelated ! and the explicitly passed B survive.
}
static void foreign_key_ticket(NativeWindow* window, HWND hwnd, Input* input, InputEvent* events) {
    require(PostMessageW(hwnd, WM_KEYDOWN, VK_F5, 1), 118);
    require(platform_window_poll_timeout(window, 0, 0, input) == 1 && select_events(input, events, INPUT_KEY_DOWN, INPUT_KEY_DOWN) == 1, 119);
    KeyTicket current = events[0].key_ticket;
    require(current.window != retired_ticket.window && current.sequence, 120);
    require(platform_window_key_decision(window, retired_ticket.window, current.sequence, 1) == 0, 121);
    require(platform_window_key_decision(window, current.window, current.sequence, 1) == 1, 122);
}
#define platform_window_poll(window, wait, input) poll_with_decisions(window, wait, INFINITE, input)
#define platform_window_poll_timeout(window, wait, timeout, input) poll_with_decisions(window, wait, timeout, input)
static DWORD WINAPI post_wakeup(void* context) {
    Sleep(20);
    return !PostMessageW((HWND)context, WM_KEYDOWN, VK_F6, 1);
}
static void timed_poll(NativeWindow* window, HWND hwnd, Input* input, InputEvent* events) {
    // Drain creation/focus/paint before exercising an idle deadline.
    for (uint32_t i = 0; i < 4; ++i) require(platform_window_poll_timeout(window, 0, 0, input) == 1, 81);
    require(platform_window_poll_timeout(window, 1, 0, input) == 1 && !input->count, 82);
    ULONGLONG start = GetTickCount64();
    uint32_t polls = 0;
    for (;;) {
        ULONGLONG elapsed = GetTickCount64() - start;
        if (elapsed >= 40) break;
        uint32_t remaining = 40 - (uint32_t)elapsed;
        require(platform_window_poll_timeout(window, 1, remaining, input) == 1 && !input->count, 83);
        require(++polls < 100, 84);
    }
    require(GetTickCount64() - start < 3000 && !input->dirty, 85);
    // An already inspected (but unremoved) native message must still wake poll.
    require(PostMessageW(hwnd, WM_KEYDOWN, VK_F5, 1), 86);
    MSG observed;
    require(PeekMessageW(&observed, hwnd, WM_KEYDOWN, WM_KEYDOWN, PM_NOREMOVE), 87);
    require(platform_window_poll_timeout(window, 1, 1000, input) == 1 &&
        select_events(input, events, INPUT_KEY_DOWN, INPUT_KEY_DOWN) == 1 && events[0].key == INPUT_KEY_F5, 88);
    HANDLE worker = CreateThread(NULL, 0, &post_wakeup, hwnd, 0, NULL);
    require(worker != NULL, 89);
    start = GetTickCount64();
    do {
        require(platform_window_poll_timeout(window, 1, 1000, input) == 1, 90);
        require(GetTickCount64() - start < 3000, 91);
    } while (!select_events(input, events, INPUT_KEY_DOWN, INPUT_KEY_DOWN));
    require(events[0].key == INPUT_KEY_F6, 92);
    require(WaitForSingleObject(worker, 1000) == WAIT_OBJECT_0, 93);
    DWORD status;
    require(GetExitCodeThread(worker, &status) && !status && CloseHandle(worker), 94);
    platform_window_invalidate(window);
    require(platform_window_poll_timeout(window, 1, INFINITE, input) == 1 && input->dirty, 95);
}
int main(void) {
    NativeWindow* window = platform_window_open("Ordered input check", 64, 64);
    require(window != NULL, 1);
    WindowHandles handles;
    require(platform_window_handles(window, &handles), 2);
    HWND hwnd = (HWND)handles.window;
    ShowWindow(hwnd, SW_HIDE);
    Input* input = calloc(1, sizeof(*input));
    InputEvent* events = calloc(INPUT_CAPACITY, sizeof(*events));
    require(input != NULL && events != NULL, 60);
    require(platform_window_poll(window, 0, input) == 1, 3);
    timed_poll(window, hwnd, input, events);
    key_protocol(window, hwnd, input, events);
    require(PostMessageW(hwnd, WM_LBUTTONDOWN, MK_LBUTTON, MAKELPARAM(10, 11)), 4);
    require(PostMessageW(hwnd, WM_MOUSEMOVE, MK_LBUTTON, MAKELPARAM(22, 23)), 5);
    require(PostMessageW(hwnd, WM_LBUTTONUP, 0, MAKELPARAM(30, 31)), 6);
    require(PostMessageW(hwnd, WM_LBUTTONDOWN, MK_LBUTTON, MAKELPARAM(40, 41)), 7);
    require(PostMessageW(hwnd, WM_LBUTTONUP, 0, MAKELPARAM(50, 51)), 8);
    require(PostMessageW(hwnd, WM_MOUSEMOVE, 0, MAKELPARAM(60, 61)), 9);
    require(platform_window_poll(window, 0, input) == 1, 10);
    require(select_events(input, events, INPUT_MOVE, INPUT_CANCEL) == 6, 11);
    require(events[0].kind == INPUT_PRESS && events[0].x == 10 && events[0].y == 11, 12);
    require(events[1].kind == INPUT_MOVE && events[1].x == 22 && events[1].y == 23, 13);
    require(events[2].kind == INPUT_RELEASE && events[2].x == 30 && events[2].y == 31, 14);
    require(events[3].kind == INPUT_PRESS && events[3].x == 40 && events[3].y == 41, 15);
    require(events[4].kind == INPUT_RELEASE && events[4].x == 50 && events[4].y == 51, 16);
    require(events[5].kind == INPUT_MOVE && events[5].x == 60 && !input->down, 17);
    require(platform_window_poll(window, 0, input) == 1 && input->count == 0, 18);
    require(PostMessageW(hwnd, WM_LBUTTONDOWN, MK_LBUTTON, MAKELPARAM(10, 11)), 19);
    require(platform_window_poll(window, 0, input) == 1 && input->down, 20);
    ReleaseCapture();
    require(platform_window_poll(window, 0, input) == 1 && !input->down, 21);
    require(select_events(input, events, INPUT_CANCEL, INPUT_CANCEL) == 1, 22);
    POINT a = {12, 13}, b = {22, 23};
    require(ClientToScreen(hwnd, &a) && ClientToScreen(hwnd, &b), 23);
    require(PostMessageW(hwnd, WM_MOUSEWHEEL, MAKEWPARAM(0, 30), MAKELPARAM(a.x, a.y)), 24);
    require(PostMessageW(hwnd, WM_MOUSEWHEEL, MAKEWPARAM(0, (WORD)-60), MAKELPARAM(b.x, b.y)), 25);
    require(PostMessageW(hwnd, WM_MOUSEMOVE, 0, MAKELPARAM(90, 91)), 26);
    require(platform_window_poll(window, 0, input) == 1, 27);
    require(select_events(input, events, INPUT_MOVE, INPUT_WHEEL) == 3, 28);
    require(events[0].kind == INPUT_WHEEL && events[0].delta == 0.25f && events[0].x == 12 && events[0].y == 13, 29);
    require(events[1].kind == INPUT_WHEEL && events[1].delta == -0.5f && events[1].x == 22 && events[1].y == 23, 30);
    require(events[2].kind == INPUT_MOVE && events[2].x == 90 && input->mouse_y == 91, 31);
    require(PostMessageW(hwnd, WM_KEYDOWN, VK_RETURN, 1), 32);
    require(PostMessageW(hwnd, WM_KEYDOWN, VK_RETURN, (LPARAM)((1ULL << 30) | 1)), 33);
    require(PostMessageW(hwnd, WM_KEYUP, VK_RETURN, (LPARAM)((3ULL << 30) | 1)), 34);
    require(platform_window_poll(window, 0, input) == 1, 35);
    require(select_events(input, events, INPUT_KEY_DOWN, INPUT_KEY_UP) == 3, 36);
    require(events[0].key == INPUT_KEY_ENTER && !events[0].repeat && events[0].kind == INPUT_KEY_DOWN, 37);
    require(events[1].repeat == 1 && events[2].kind == INPUT_KEY_UP && !events[2].repeat, 38);
    SendMessageW(hwnd, WM_KILLFOCUS, 0, 0);
    SendMessageW(hwnd, WM_SETFOCUS, 0, 0);
    require(PostMessageW(hwnd, WM_SIZE, SIZE_RESTORED, MAKELPARAM(200, 100)), 39);
    require(platform_window_poll(window, 0, input) == 1, 40);
    require(select_events(input, events, INPUT_FOCUS_IN, INPUT_RESIZE) == 3, 41);
    require(events[0].kind == INPUT_FOCUS_OUT && events[1].kind == INPUT_FOCUS_IN &&
        events[2].kind == INPUT_RESIZE && events[2].width == 200 && events[2].height == 100, 42);
    require(PostMessageW(hwnd, WM_CHAR, 'A', 1), 46);
    require(PostMessageW(hwnd, WM_CHAR, 0xd83d, 1), 47);
    require(PostMessageW(hwnd, WM_CHAR, 0xde00, 1), 48);
    require(PostMessageW(hwnd, WM_UNICHAR, 0x4e2d, 1), 49);
    require(platform_window_poll(window, 0, input) == 1, 50);
    require(select_events(input, events, INPUT_TEXT, INPUT_TEXT) == 3, 51);
    require(events[0].scalar == 'A' && events[1].scalar == 0x1f600 && events[2].scalar == 0x4e2d, 52);
    SendMessageW(hwnd, WM_CHAR, 0xd83d, 1);
    SendMessageW(hwnd, WM_KILLFOCUS, 0, 0);
    SendMessageW(hwnd, WM_SETFOCUS, 0, 0);
    SendMessageW(hwnd, WM_CHAR, 0xde00, 1);
    require(platform_window_poll(window, 0, input) == 1, 53);
    require(select_events(input, events, INPUT_TEXT, INPUT_TEXT) == 1 && events[0].scalar == 0xfffd, 54);
    SendMessageW(hwnd, WM_IME_STARTCOMPOSITION, 0, 0);
    SendMessageW(hwnd, WM_CHAR, 'x', 1);
    SendMessageW(hwnd, WM_IME_ENDCOMPOSITION, 0, 0);
    SendMessageW(hwnd, WM_IME_COMPOSITION, 0, GCS_RESULTSTR);
    SendMessageW(hwnd, WM_CHAR, 'b', 1);
    require(platform_window_poll(window, 0, input) == 1, 70);
    require(select_events(input, events, INPUT_COMPOSITION_START, INPUT_COMPOSITION_END) == 2 &&
        events[0].kind == INPUT_COMPOSITION_START && events[1].kind == INPUT_COMPOSITION_END, 71);
    require(select_events(input, events, INPUT_TEXT, INPUT_TEXT) == 1 && events[0].scalar == 'b', 72);
    SendMessageW(hwnd, WM_IME_STARTCOMPOSITION, 0, 0);
    SendMessageW(hwnd, WM_KEYDOWN, VK_ESCAPE, 1);
    require(platform_window_poll(window, 0, input) == 1 && input->count == 2 &&
        input->events[1].kind == INPUT_COMPOSITION_END, 73);
    SendMessageW(hwnd, WM_KEYDOWN, 'B', 1);
    SendMessageW(hwnd, WM_KEYUP, 'B', 1);
    SendMessageW(hwnd, WM_KEYDOWN, '7', 1);
    SendMessageW(hwnd, WM_KEYDOWN, VK_F24, 1);
    SendMessageW(hwnd, WM_SYSKEYDOWN, 'Q', (LPARAM)(1ULL << 29));
    SendMessageW(hwnd, WM_SYSKEYUP, 'Q', (LPARAM)(3ULL << 29));
    require(platform_window_poll(window, 0, input) == 1, 74);
    require(select_events(input, events, INPUT_KEY_DOWN, INPUT_KEY_UP) == 6, 75);
    require(events[0].key == INPUT_KEY_B && events[1].kind == INPUT_KEY_UP && events[2].key == INPUT_KEY_DIGIT_7 && events[3].key == INPUT_KEY_F24, 76);
    require(events[4].key == INPUT_KEY_Q && (events[4].modifiers & INPUT_ALT) && events[5].kind == INPUT_KEY_UP, 77);
    for (uint32_t i = 0; i <= INPUT_CAPACITY; ++i)
        require(PostMessageW(hwnd, WM_MOUSEWHEEL, MAKEWPARAM(0, 120), MAKELPARAM(a.x, a.y)), 43);
    require(platform_window_poll(window, 0, input) == -1, 44);
    require(platform_window_poll(window, 0, input) == -1, 45);
    platform_window_close(window);
    NativeWindow* system_window = platform_window_open("System close check", 64, 64);
    require(system_window != NULL && platform_window_handles(system_window, &handles), 78);
    hwnd = (HWND)handles.window; ShowWindow(hwnd, SW_HIDE);
    require(platform_window_poll(system_window, 0, input) == 1, 79);
    foreign_key_ticket(system_window, hwnd, input, events);
    SendMessageW(hwnd, WM_SYSKEYDOWN, VK_F4, (LPARAM)(1ULL << 29));
    require(platform_window_poll(system_window, 0, input) == 0, 80);
    platform_window_close(system_window);
    free(events); free(input);
    fprintf(stderr, "Native ordered input passed: timed idle/old/new message wakeup, click/wheel/repeat/lifecycle, Unicode/composition gates, broader named/system keys, Alt+F4 close and overflow\n");
    return 0;
}
