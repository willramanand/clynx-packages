// Original private Win32 manual-reset completion signal adapter.
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <stdint.h>
void* platform_signal_open(void) { return CreateEventW(NULL, TRUE, FALSE, NULL); }
int platform_signal_set(void* state) { return state && SetEvent((HANDLE)state); }
int platform_signal_reset(void* state) { return state && ResetEvent((HANDLE)state); }
int platform_signal_wait(void* state, uint32_t milliseconds) {
    DWORD status = WaitForSingleObject((HANDLE)state, milliseconds);
    return status == WAIT_OBJECT_0 ? 1 : status == WAIT_TIMEOUT ? 0 : -1;
}
int platform_signal_close(void* state) { return state && CloseHandle((HANDLE)state); }
