/* M1 GPU tests: shared host scaffolding. Backend-neutral C11 over include/rhift.h only (no d3d12.h / vulkan.h): the
   same test source drives every backend. Environment:
     RHIFT_TEST_BACKEND = d3d12 (default) | vulkan
     RHIFT_TEST_ADAPTER = warp (default: the software adapter, gate) | hw (first integrated / discrete adapter)
   Log hook: counts ERROR / WARNING lines (thread-safe: D3D12 debug messages may arrive on the runtime's thread) and
   keeps the last live-object check line. Exit code = failed-check count (capped). */
#ifndef RHIFT_GPU_COMMON_H
#define RHIFT_GPU_COMMON_H

#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "rhift.h"

static int g_run, g_failed;
static const char *g_test = "gpu";

static inline void check_status(RhiftStatus got, RhiftStatus want, const char *what, int line)
{
    g_run++;
    if (got == want) return;
    g_failed++;
    fprintf(stderr, "%s FAIL line %d: %s -> %d, want %d\n", g_test, line, what, got, want);
}
#define EXPECT(expr, want) check_status((expr), (want), #expr, __LINE__)
#define EXPECT_TRUE(cond) check_status((cond) ? 0 : 1, 0, #cond, __LINE__)

/* ---- log hook ---- */

#define LIVE_LINE_BYTES 256
typedef struct GpuLog {
    CRITICAL_SECTION lock;
    int errors, warnings, infos;
    int live_lines;
    char live[LIVE_LINE_BYTES]; /* last "live-object check" line */
    int bad_lines;              /* len / NUL / bound contract broken */
} GpuLog;

static GpuLog g_log;

static inline void gpu_log_fn(void *user, uint32_t level, const char *msg, size_t len)
{
    GpuLog *l = (GpuLog *)user;
    EnterCriticalSection(&l->lock);
    if (!msg || len >= RHIFT_MAX_LOG_BYTES || msg[len] != 0 || strlen(msg) != len) l->bad_lines++;
    const char *tag = level == RHIFT_LOG_ERROR ? "ERROR" : level == RHIFT_LOG_WARNING ? "WARN" : "INFO";
    if (level == RHIFT_LOG_ERROR) l->errors++;
    else if (level == RHIFT_LOG_WARNING) l->warnings++;
    else l->infos++;
    if (msg && strstr(msg, "live-object check")) {
        l->live_lines++;
        strncpy_s(l->live, sizeof l->live, msg, _TRUNCATE);
    }
    fprintf(stderr, "  [%s] %s\n", tag, msg ? msg : "(null)");
    LeaveCriticalSection(&l->lock);
}

static inline void gpu_log_init(void) { InitializeCriticalSection(&g_log.lock); }

static inline void gpu_log_counts(int *errors, int *warnings)
{
    EnterCriticalSection(&g_log.lock);
    *errors = g_log.errors;
    *warnings = g_log.warnings;
    LeaveCriticalSection(&g_log.lock);
}

/* ---- environment ---- */

static inline const char *env_or(const char *name, const char *fallback)
{
    static char buf[2][64];
    static int slot;
    char *b = buf[slot++ & 1];
    DWORD n = GetEnvironmentVariableA(name, b, sizeof buf[0]);
    return n && n < sizeof buf[0] ? b : fallback;
}

static inline uint32_t test_backend(void)
{
    const char *b = env_or("RHIFT_TEST_BACKEND", "d3d12");
    if (!strcmp(b, "d3d12")) return RHIFT_BACKEND_D3D12;
    if (!strcmp(b, "vulkan")) return RHIFT_BACKEND_VULKAN;
    fprintf(stderr, "%s: unknown RHIFT_TEST_BACKEND '%s'\n", g_test, b);
    exit(250);
}

/* 1 = hardware adapter wanted, 0 = WARP / software. */
static inline int test_wants_hw(void)
{
    const char *a = env_or("RHIFT_TEST_ADAPTER", "warp");
    if (!strcmp(a, "warp")) return 0;
    if (!strcmp(a, "hw")) return 1;
    fprintf(stderr, "%s: unknown RHIFT_TEST_ADAPTER '%s'\n", g_test, a);
    exit(250);
}

static inline double now_ms(void)
{
    LARGE_INTEGER f, t;
    QueryPerformanceFrequency(&f);
    QueryPerformanceCounter(&t);
    return (double)t.QuadPart * 1000.0 / (double)f.QuadPart;
}

static inline const char *adapter_type_name(uint32_t t)
{
    switch (t) {
    case RHIFT_ADAPTER_TYPE_SOFTWARE: return "software";
    case RHIFT_ADAPTER_TYPE_INTEGRATED: return "integrated";
    case RHIFT_ADAPTER_TYPE_DISCRETE: return "discrete";
    default: return "unknown";
    }
}

/* Index of the adapter the environment asks for, or UINT32_MAX. */
static inline uint32_t pick_adapter(const RhiftApiV1 *api, RhiftInstance inst, int hw)
{
    uint32_t n = 0;
    if (api->adapter_count(inst, &n) != RHIFT_OK) return UINT32_MAX;
    for (uint32_t i = 0; i < n; i++) {
        RhiftAdapterInfo info;
        memset(&info, 0, sizeof info);
        info.size = sizeof info;
        if (api->adapter_info(inst, i, &info) != RHIFT_OK) continue;
        int is_hw = info.type == RHIFT_ADAPTER_TYPE_INTEGRATED || info.type == RHIFT_ADAPTER_TYPE_DISCRETE;
        if (hw ? !is_hw : info.type != RHIFT_ADAPTER_TYPE_SOFTWARE) continue; /* UNKNOWN: never picked */
        return i;
    }
    return UINT32_MAX;
}

/* ---- descs ---- */

static inline RhiftInstanceDesc instance_desc(uint32_t backend, uint32_t flags)
{
    RhiftInstanceDesc d;
    memset(&d, 0, sizeof d);
    d.size = sizeof d;
    d.backend = backend;
    d.flags = flags;
    d.log_fn = gpu_log_fn;
    d.log_user = &g_log;
    return d;
}

static inline RhiftDeviceDesc device_desc(uint32_t adapter)
{
    RhiftDeviceDesc d;
    memset(&d, 0, sizeof d);
    d.size = sizeof d;
    d.adapter_index = adapter;
    return d;
}

#endif
