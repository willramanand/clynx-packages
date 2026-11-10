#ifndef GPUI_C3_INPUT_WAIT_H
#define GPUI_C3_INPUT_WAIT_H
// Private wait seam: deterministic failure/argument checks without OS input.
// The caller owns the window/message queue on its thread.
typedef DWORD (WINAPI *InputWaitFn)(DWORD, const HANDLE*, DWORD, DWORD, DWORD);
static int input_wait(InputWaitFn wait_fn, int requested, uint32_t dirty, uint32_t queued, uint32_t timeout_ms) {
    if (!requested || dirty || queued) return 1;
    return wait_fn(0, NULL, timeout_ms, QS_ALLINPUT, MWMO_INPUTAVAILABLE) != WAIT_FAILED;
}
#endif
