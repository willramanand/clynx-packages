// Execute the actual native adapter against a fake thread message queue.
// No windows are created; no real messages, text or input are dispatched.
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>
static MSG queue[32];
static unsigned test_queue_count, translated_keys;
static BOOL WINAPI fake_peek(LPMSG output, HWND window, UINT first, UINT last, UINT flags) {
    (void)first; (void)last;
    for (unsigned i = 0; i < test_queue_count; i++) {
        if (window && queue[i].hwnd != window && queue[i].message != WM_QUIT) continue;
        *output = queue[i];
        if (flags & PM_REMOVE) { for (unsigned j = i + 1; j < test_queue_count; j++) queue[j-1] = queue[j]; test_queue_count--; }
        return TRUE;
    }
    return FALSE;
}
static BOOL WINAPI fake_translate(const MSG* message) {
    if (message->message == WM_KEYDOWN || message->message == WM_SYSKEYDOWN) translated_keys++;
    return TRUE;
}
static LRESULT WINAPI fake_dispatch(const MSG* message);
static BOOL WINAPI fake_keyboard(PBYTE state) { memset(state, 0, 256); return TRUE; }
static HKL WINAPI fake_layout(DWORD thread) { (void)thread; return (HKL)(uintptr_t)0x409; }
static int WINAPI fake_unicode(UINT key, UINT scan, const BYTE* state, LPWSTR text, int count, UINT flags, HKL layout) {
    (void)key; (void)scan; (void)state; (void)text; (void)count; (void)flags; (void)layout; return 0;
}
static DWORD WINAPI fake_wait(DWORD count, const HANDLE* handles, DWORD timeout, DWORD mask, DWORD flags) {
    (void)count; (void)handles; (void)timeout; (void)mask; (void)flags; return WAIT_TIMEOUT;
}
#define PeekMessageW fake_peek
#define TranslateMessage fake_translate
#define DispatchMessageW fake_dispatch
#define GetKeyboardState fake_keyboard
#define GetKeyboardLayout fake_layout
#define ToUnicodeEx fake_unicode
#define MsgWaitForMultipleObjectsEx fake_wait
#include "../../../src/platform/windows/native/window.c"
static LRESULT WINAPI fake_dispatch(const MSG* message) {
    NativeWindow* window = (NativeWindow*)message->hwnd;
    if (!window) return 0;
    InputEvent event = {0};
    if (message->message == WM_KEYDOWN) {
        event.kind = INPUT_KEY_DOWN; event.key = input_key_code((uint32_t)message->wParam);
        event.key_ticket = (KeyTicket){window->identity, window->dispatch_key};
        if (!event.key_ticket.sequence) event.key_ticket = (KeyTicket){0};
        enqueue(window, event);
    } else if (message->message == WM_CHAR) {
        event.kind = INPUT_TEXT; event.scalar = (uint32_t)message->wParam; enqueue(window, event);
    } else if (message->message == WM_CLOSE) window->closed = 1;
    else if (message->message == WM_DESTROY) { window->closed = 1; window->window = NULL; }
    return 0;
}
static void require(int value, int code) {
    if (!value) { fprintf(stderr, "MULTI WINDOW PACKET FAILED: %d\n", code); exit(code); }
}
static NativeWindow* make_window(uint64_t identity) {
    NativeWindow* window = calloc(1, sizeof(*window)); require(window != NULL, 1);
    window->window = (HWND)window; window->identity = identity; window->thread = GetCurrentThreadId();
    return window;
}
static void post(NativeWindow* window, UINT kind, WPARAM value) {
    require(test_queue_count < 32, 2); queue[test_queue_count++] = (MSG){.hwnd=(HWND)window,.message=kind,.wParam=value,.lParam=1};
}
int main(void) {
    NativeWindow* a = make_window(1); NativeWindow* b = make_window(2);
    Input* input = calloc(1, sizeof(*input)); require(input != NULL, 3);
    post(a, WM_KEYDOWN, VK_F5); post(b, WM_CHAR, '?'); post(a, WM_CHAR, '!');
    require(platform_window_poll_timeout(b, 0, 0, input) == 1 && input->count == 1 && input->events[0].scalar == '?', 4);
    require(test_queue_count == 2 && !a->input.count && !translated_keys, 5);
    require(platform_window_poll_timeout(a, 0, 0, input) == 1 && input->count == 1 && input->events[0].key_ticket.sequence, 6);
    KeyTicket ticket = input->events[0].key_ticket;
    require(platform_window_poll_timeout(a, 0, 0, input) == -3, 7);
    post(b, WM_CHAR, 'B');
    require(platform_window_poll_timeout(b, 0, 0, input) == 1 && input->count == 1 && input->events[0].scalar == 'B' && test_queue_count == 1, 8);
    require(platform_window_key_decision(b, ticket.window, ticket.sequence, 0) == 0, 9);
    require(platform_window_key_decision(a, ticket.window, ticket.sequence, 1) == 1 && !translated_keys, 10);
    require(platform_window_poll_timeout(a, 0, 0, input) == 1 && input->count == 1 && input->events[0].scalar == '!', 11);
    post(b, WM_CLOSE, 0);
    require(platform_window_poll_timeout(a, 0, 0, input) == 1 && !b->closed && test_queue_count == 1, 12);
    require(platform_window_poll_timeout(b, 0, 0, input) == 0 && platform_window_poll_timeout(a, 0, 0, input) == 1, 13);
    NativeWindow* c = make_window(3);
    post(c, WM_DESTROY, 0); post(a, WM_CHAR, 'A');
    require(platform_window_poll_timeout(c, 0, 0, input) == 0 && test_queue_count == 1 && !a->input.count, 15);
    require(platform_window_poll_timeout(a, 0, 0, input) == 1 && input->count == 1 && input->events[0].scalar == 'A', 16);
    free(c);
    post(NULL, WM_QUIT, 0);
    require(platform_window_poll_timeout(a, 0, 0, input) == 0 && thread_quit_requested, 14);
    free(a); free(b); free(input);
    puts("Native multi-window packet checks passed with fake queue: window isolation, ordered key decisions, independent input/close and no foreign translation");
    return 0;
}
