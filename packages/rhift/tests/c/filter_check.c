/* M0 step 0.2b item 3: Rhift installs no process-wide crash handler (the C3 stdlib's @init did:
   SetUnhandledExceptionFilter at static init / DLL load). cl /std:c11 /W4 /WX /MT, no extra libs.
   Static (default): links rhift.lib (or rhift_nostd.lib with RHIFT_SELFTEST: the whole PAL + no-stdlib checks).
     main compares the filter with the CRT's own (__scrt_unhandled_exception_filter, set during CRT startup) at
     entry (catches static-init installs, e.g. C3 stdlib @init) and after calling into Rhift.
   DLL (RHIFT_DLL): LoadLibraryExW(rhift.dll) at runtime; filter compared before load, after load, after a call. */
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <stdint.h>
#include <stdio.h>

#include "rhift.h"

typedef RhiftStatus (*GetApiFn)(uint32_t version, const RhiftApiV1 **out);

static LPTOP_LEVEL_EXCEPTION_FILTER read_filter(void)
{
    LPTOP_LEVEL_EXCEPTION_FILTER f = SetUnhandledExceptionFilter(NULL);
    SetUnhandledExceptionFilter(f);
    return f;
}

/* Table + a None-backend instance / device round trip: the ABI paths a host runs first. */
static int call_get_api(GetApiFn get_api)
{
    const RhiftApiV1 *t = NULL;
    if (get_api(RHIFT_API_VERSION_1, &t) != RHIFT_OK || !t) return 0;
    RhiftInstanceDesc d = { sizeof d, 0, RHIFT_BACKEND_NONE, 0, NULL, NULL, NULL };
    RhiftDeviceDesc dd = { sizeof dd, 0, 0, 0, 0 };
    RhiftInstance inst = NULL;
    RhiftDevice dev;
    return t->instance_create(&d, &inst) == RHIFT_OK && t->device_create(inst, &dd, &dev) == RHIFT_OK &&
        t->device_destroy(inst, dev) == RHIFT_OK && t->instance_destroy(inst) == RHIFT_OK;
}

static int same(const char *when, LPTOP_LEVEL_EXCEPTION_FILTER want, LPTOP_LEVEL_EXCEPTION_FILTER got)
{
    if (want == got) return 1;
    fprintf(stderr, "filter_check: unhandled-exception filter changed %s: %p -> %p\n", when, (void *)want, (void *)got);
    return 0;
}

#ifdef RHIFT_DLL
int main(void)
{
    LPTOP_LEVEL_EXCEPTION_FILTER before = read_filter();
    HMODULE dll = LoadLibraryExW(L"rhift.dll", NULL, LOAD_LIBRARY_SEARCH_APPLICATION_DIR);
    if (!dll) { fprintf(stderr, "filter_check: LoadLibraryExW(rhift.dll) failed %lu\n", GetLastError()); return 1; }
    if (!same("by loading rhift.dll", before, read_filter())) return 2;
    GetApiFn get_api = (GetApiFn)(void (*)(void))GetProcAddress(dll, "rhift_get_api");
    if (!get_api || !call_get_api(get_api)) { fputs("filter_check: rhift_get_api missing or wrong\n", stderr); return 3; }
    if (!same("by calling rhift_get_api", before, read_filter())) return 4;
    FreeLibrary(dll);
    puts("filter_check: dll load + call leave the unhandled-exception filter untouched");
    return 0;
}
#else
#ifdef RHIFT_SELFTEST
uint32_t rhift_nostd_selftest(void);
#endif

/* The /MT CRT's own filter (libcmt utility_desktop: installed during CRT startup before main). Anything else at
   main = some static initializer replaced it. Link error here = CRT internals changed: re-derive the baseline. */
LONG WINAPI __scrt_unhandled_exception_filter(EXCEPTION_POINTERS *pointers);

int main(void)
{
    LPTOP_LEVEL_EXCEPTION_FILTER crt = __scrt_unhandled_exception_filter;
    if (!same("by static initializers (C3 @init?) vs CRT baseline", crt, read_filter())) return 2;
    if (!call_get_api(rhift_get_api)) { fputs("filter_check: rhift_get_api wrong\n", stderr); return 3; }
#ifdef RHIFT_SELFTEST
    uint32_t failed = rhift_nostd_selftest();
    if (failed) { fprintf(stderr, "filter_check: rhift_nostd_selftest: %u failed\n", failed); return 5; }
#endif
    if (!same("by calling into Rhift", crt, read_filter())) return 4;
    puts("filter_check: static link + calls leave the unhandled-exception filter untouched");
    return 0;
}
#endif
