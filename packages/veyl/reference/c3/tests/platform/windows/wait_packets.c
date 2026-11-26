// Deterministic private wait contract checks; no window or user input.
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include "../../../src/platform/windows/native/input_wait.h"
static uint32_t calls, interval;
static DWORD outcome;
static HANDLE expected_signal;
static void require(int condition, int code) {
    if (!condition) { fprintf(stderr, "WAIT CHECK FAILED: %d\n", code); exit(code); }
}
static DWORD WINAPI fake_wait(DWORD count, const HANDLE* handles, DWORD timeout, DWORD mask, DWORD flags) {
    require(expected_signal ? count == 1 && handles && handles[0] == expected_signal : count == 0 && handles == NULL, 1);
    require(mask == QS_ALLINPUT && flags == MWMO_INPUTAVAILABLE, 2);
    ++calls; interval = timeout; return outcome;
}
int main(void) {
    require(input_wait(&fake_wait, 0, 0, 0, INFINITE) && !calls, 3);
    require(input_wait(&fake_wait, 1, 1, 0, INFINITE) && !calls, 4);
    require(input_wait(&fake_wait, 1, 0, 3, INFINITE) && !calls, 5);
    outcome = WAIT_TIMEOUT;
    require(input_wait(&fake_wait, 1, 0, 0, 25) && calls == 1 && interval == 25, 6);
    require(input_wait(&fake_wait, 1, 0, 0, 0) && calls == 2 && interval == 0, 7);
    outcome = WAIT_OBJECT_0;
    require(input_wait(&fake_wait, 1, 0, 0, INFINITE) && calls == 3 && interval == INFINITE, 8);
    outcome = WAIT_FAILED;
    require(!input_wait(&fake_wait, 1, 0, 0, 12) && calls == 4 && interval == 12, 9);
    expected_signal = (HANDLE)(uintptr_t)0x1234;
    outcome = WAIT_OBJECT_0;
    require(input_wait_wake(&fake_wait, 1, 0, 0, INFINITE, expected_signal) && calls == 5 && interval == INFINITE, 10);
    outcome = WAIT_TIMEOUT;
    require(input_wait_wake(&fake_wait, 1, 0, 0, 19, expected_signal) && calls == 6 && interval == 19, 11);
    outcome = WAIT_FAILED;
    require(!input_wait_wake(&fake_wait, 1, 0, 0, 19, expected_signal) && calls == 7, 12);
    require(input_wait_wake(&fake_wait, 1, 1, 0, 19, expected_signal) && calls == 7, 13);
    fprintf(stderr, "Native wait contract checks passed with fake wait: finite/zero/infinite intervals, input-available flags, queued/dirty bypass and failure\n");
    return 0;
}
