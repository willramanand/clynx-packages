/* M1 GPU tests: shared host scaffolding. Backend-neutral C11 over include/rhift.h only (no d3d12.h / vulkan.h): the
   same test source drives every backend. Environment:
     RHIFT_TEST_BACKEND = d3d12 (default) | vulkan
     RHIFT_TEST_ADAPTER = warp (default: the software adapter, gate) | hw (first integrated / discrete adapter)
     RHIFT_TEST_INSTANCE_FLAGS = comma list of sync_validation, gpu_validation, gpu_crash_info (H0e): OR'd into every
       instance_desc that asks for DEBUG (they need it), so a whole test runs under those toggles (gate)
     RHIFT_TEST_DEVICE_FLAGS = legacy_barriers (H0b): RHIFT_DEVICE_FLAG_LEGACY_BARRIERS on every device_desc
   Log hook: counts ERROR / WARNING lines (thread-safe: D3D12 debug messages may arrive on the runtime's thread) and
   keeps the last live-object check line. Exit code = failed-check count (capped). Hosts: Windows (cl) and POSIX
   (gcc -std=c11 -pedantic, Linux suite): only the lock / env / clock shims below differ. */
#ifndef RHIFT_GPU_COMMON_H
#define RHIFT_GPU_COMMON_H

#ifdef _WIN32
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#else
#define _POSIX_C_SOURCE 200809L
#include <pthread.h>
#include <time.h>
#endif
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "rhift.h"

/* ---- host shims ---- */

#ifdef _WIN32
typedef CRITICAL_SECTION GpuLock;
static inline void gpu_lock_init(GpuLock *l) { InitializeCriticalSection(l); }
static inline void gpu_lock(GpuLock *l) { EnterCriticalSection(l); }
static inline void gpu_unlock(GpuLock *l) { LeaveCriticalSection(l); }
static inline void gpu_atomic_inc(volatile int *v) { InterlockedIncrement((volatile LONG *)v); } /* LONG = int size */
#else
typedef pthread_mutex_t GpuLock;
static inline void gpu_lock_init(GpuLock *l) { pthread_mutex_init(l, NULL); }
static inline void gpu_lock(GpuLock *l) { pthread_mutex_lock(l); }
static inline void gpu_unlock(GpuLock *l) { pthread_mutex_unlock(l); }
static inline void gpu_atomic_inc(volatile int *v) { __atomic_fetch_add(v, 1, __ATOMIC_RELAXED); }
#endif

/* Threads: start fn(arg); join with a bound (1 = joined, 0 = still running after timeout_ms: left detached). */
typedef void (*GpuThreadFn)(void *arg);
typedef struct GpuThread {
    GpuThreadFn fn;
    void *arg;
    GpuLock lock;
    int done;
#ifdef _WIN32
    HANDLE h;
#else
    pthread_t t;
    int started;
#endif
} GpuThread;

static inline void gpu_thread_body(GpuThread *t)
{
    t->fn(t->arg);
    gpu_lock(&t->lock);
    t->done = 1;
    gpu_unlock(&t->lock);
}

static inline int gpu_thread_done(GpuThread *t)
{
    gpu_lock(&t->lock);
    int d = t->done;
    gpu_unlock(&t->lock);
    return d;
}

#ifdef _WIN32
static DWORD WINAPI gpu_thread_main(LPVOID p) { gpu_thread_body((GpuThread *)p); return 0; }
static inline void gpu_sleep_ms(unsigned ms) { Sleep(ms); }
static inline int gpu_thread_start(GpuThread *t, GpuThreadFn fn, void *arg)
{
    t->fn = fn; t->arg = arg; t->done = 0;
    gpu_lock_init(&t->lock);
    t->h = CreateThread(NULL, 0, gpu_thread_main, t, 0, NULL);
    return t->h != NULL;
}
static inline int gpu_thread_join(GpuThread *t, unsigned timeout_ms)
{
    if (!t->h) return 0;
    DWORD r = WaitForSingleObject(t->h, timeout_ms);
    if (r != WAIT_OBJECT_0) return 0;
    CloseHandle(t->h);
    t->h = NULL;
    return 1;
}
#else
static void *gpu_thread_main(void *p) { gpu_thread_body((GpuThread *)p); return NULL; }
static inline void gpu_sleep_ms(unsigned ms)
{
    struct timespec ts;
    ts.tv_sec = ms / 1000;
    ts.tv_nsec = (long)(ms % 1000) * 1000000L;
    while (nanosleep(&ts, &ts) != 0) {}
}
static inline int gpu_thread_start(GpuThread *t, GpuThreadFn fn, void *arg)
{
    t->fn = fn; t->arg = arg; t->done = 0;
    gpu_lock_init(&t->lock);
    t->started = pthread_create(&t->t, NULL, gpu_thread_main, t) == 0;
    return t->started;
}
static inline int gpu_thread_join(GpuThread *t, unsigned timeout_ms)
{
    if (!t->started) return 0;
    for (unsigned waited = 0; !gpu_thread_done(t); waited++) {
        if (waited >= timeout_ms) return 0; /* no timed join in POSIX: poll the done flag, then join */
        gpu_sleep_ms(1);
    }
    pthread_join(t->t, NULL);
    t->started = 0;
    return 1;
}
#endif

/* Bounded copy, always NUL-terminated (truncates). */
static inline void copy_str(char *dst, size_t cap, const char *src)
{
    size_t n = strlen(src);
    if (n >= cap) n = cap - 1;
    memcpy(dst, src, n);
    dst[n] = 0;
}

static int g_run;
/* Atomic: the debug-layer callback thread (gpu_log_fn) fails a test too. Read at exit, once threads are quiet. */
static volatile int g_failed;
static const char *g_test = "gpu";
/* H.2e alloc_sweep.h: while set, every check goes to the hook instead (nonzero = consumed). */
static int (*g_check_hook)(RhiftStatus got, RhiftStatus want, int line);

static inline void check_status(RhiftStatus got, RhiftStatus want, const char *what, int line)
{
    if (g_check_hook && g_check_hook(got, want, line)) return;
    g_run++;
    if (got == want) return;
    gpu_atomic_inc(&g_failed);
    fprintf(stderr, "%s FAIL line %d: %s -> %d, want %d\n", g_test, line, what, got, want);
}
#define EXPECT(expr, want) check_status((expr), (want), #expr, __LINE__)
#define EXPECT_TRUE(cond) check_status((cond) ? 0 : 1, 0, #cond, __LINE__)

/* ---- log hook ---- */

#define LIVE_LINE_BYTES 256
typedef struct GpuLog {
    GpuLock lock;
    int errors, warnings, infos;
    int live_lines;
    int live_leaked;            /* live-object check lines that do not report ": 0 leaked (" (H.2 close) */
    char live[LIVE_LINE_BYTES]; /* last "live-object check" line */
    int in_use_deleted;         /* D3D12 debug layer: an object freed while a command list / the GPU used it */
    int bad_lines;              /* len / NUL / bound contract broken */
    const char *watch;          /* substring counted into watch_hits (set under the lock; H0e toggle lines) */
    int watch_hits;
} GpuLog;

static GpuLog g_log;

static inline void gpu_log_fn(void *user, uint32_t level, const char *msg, size_t len)
{
    GpuLog *l = (GpuLog *)user;
    gpu_lock(&l->lock);
    if (!msg || len >= RHIFT_MAX_LOG_BYTES || msg[len] != 0 || strlen(msg) != len) l->bad_lines++;
    const char *tag = level == RHIFT_LOG_ERROR ? "ERROR" : level == RHIFT_LOG_WARNING ? "WARN" : "INFO";
    if (level == RHIFT_LOG_ERROR) l->errors++;
    else if (level == RHIFT_LOG_WARNING) l->warnings++;
    else l->infos++;
    if (msg && l->watch && strstr(msg, l->watch)) l->watch_hits++;
    if (msg && strstr(msg, "live-object check")) {
        l->live_lines++;
        if (!strstr(msg, ": 0 leaked (")) l->live_leaked++;
        copy_str(l->live, sizeof l->live, msg);
    }
    fprintf(stderr, "  [%s] %s\n", tag, msg ? msg : "(null)");
    /* Always a library fault (a destroy / resize freed an object the GPU may still use): fail the test at once, before
       the use-after-free that usually follows can end the process (H.2e device_drain crash). */
    if (msg && (strstr(msg, "was deleted prior to executing the command list") ||
                strstr(msg, "referenced by GPU operations in-flight"))) {
        l->in_use_deleted++;
        gpu_atomic_inc(&g_failed);
        fprintf(stderr, "%s FAIL debug layer: object deleted while in use\n", g_test);
        fflush(stderr);
    }
    gpu_unlock(&l->lock);
}

static inline void gpu_log_init(void) { gpu_lock_init(&g_log.lock); }

/* Count log lines containing `sub` from now on (NULL: stop); returns the hits counted for the previous watch. */
static inline int gpu_log_watch(const char *sub)
{
    gpu_lock(&g_log.lock);
    int hits = g_log.watch_hits;
    g_log.watch = sub;
    g_log.watch_hits = 0;
    gpu_unlock(&g_log.lock);
    return hits;
}

static inline void gpu_log_counts(int *errors, int *warnings)
{
    gpu_lock(&g_log.lock);
    *errors = g_log.errors;
    *warnings = g_log.warnings;
    gpu_unlock(&g_log.lock);
}

/* ---- environment ---- */

static inline const char *env_or(const char *name, const char *fallback)
{
    static char buf[2][64];
    static int slot;
    char *b = buf[slot++ & 1];
#ifdef _WIN32
    DWORD n = GetEnvironmentVariableA(name, b, sizeof buf[0]);
    return n && n < sizeof buf[0] ? b : fallback;
#else
    const char *v = getenv(name);
    if (!v || !v[0] || strlen(v) >= sizeof buf[0]) return fallback;
    copy_str(b, sizeof buf[0], v);
    return b;
#endif
}

static inline uint32_t test_backend(void)
{
    const char *b = env_or("RHIFT_TEST_BACKEND", "d3d12");
    if (!strcmp(b, "d3d12")) return RHIFT_BACKEND_D3D12;
    if (!strcmp(b, "vulkan")) return RHIFT_BACKEND_VULKAN;
    fprintf(stderr, "%s: unknown RHIFT_TEST_BACKEND '%s'\n", g_test, b);
    exit(250);
}

/* 1 = hardware adapter wanted, 0 = the software adapter (D3D12 WARP, Vulkan lavapipe / any CPU device). */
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
#ifdef _WIN32
    LARGE_INTEGER f, t;
    QueryPerformanceFrequency(&f);
    QueryPerformanceCounter(&t);
    return (double)t.QuadPart * 1000.0 / (double)f.QuadPart;
#else
    struct timespec t;
    clock_gettime(CLOCK_MONOTONIC, &t);
    return (double)t.tv_sec * 1000.0 + (double)t.tv_nsec / 1e6;
#endif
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
        if (!(info.flags & RHIFT_ADAPTER_FLAG_T0)) continue;                 /* cannot open a T0 device */
        return i;
    }
    return UINT32_MAX;
}

/* ---- descs ---- */

/* RHIFT_TEST_INSTANCE_FLAGS as instance flags (unknown name: exit 250). */
static inline uint32_t test_instance_flags(void)
{
    const char *v = env_or("RHIFT_TEST_INSTANCE_FLAGS", "");
    static const struct { const char *name; uint32_t flag; } names[] = {
        { "sync_validation", RHIFT_INSTANCE_FLAG_SYNC_VALIDATION },
        { "gpu_validation", RHIFT_INSTANCE_FLAG_GPU_VALIDATION },
        { "gpu_crash_info", RHIFT_INSTANCE_FLAG_GPU_CRASH_INFO },
    };
    uint32_t flags = 0;
    while (*v) {
        size_t n = strcspn(v, ",");
        int found = 0;
        for (size_t i = 0; i < sizeof names / sizeof names[0]; i++) {
            if (strlen(names[i].name) == n && !strncmp(v, names[i].name, n)) { flags |= names[i].flag; found = 1; }
        }
        if (!found) {
            fprintf(stderr, "%s: unknown RHIFT_TEST_INSTANCE_FLAGS entry in '%s'\n", g_test, v);
            exit(250);
        }
        v += n;
        if (*v == ',') v++;
    }
    return flags;
}

static inline RhiftInstanceDesc instance_desc(uint32_t backend, uint32_t flags)
{
    if (flags & RHIFT_INSTANCE_FLAG_DEBUG) flags |= test_instance_flags();
    RhiftInstanceDesc d;
    memset(&d, 0, sizeof d);
    d.size = sizeof d;
    d.backend = backend;
    d.flags = flags;
    d.log_fn = gpu_log_fn;
    d.log_user = &g_log;
    return d;
}

/* RHIFT_TEST_DEVICE_FLAGS as device flags (unknown name: exit 250). */
static inline uint32_t test_device_flags(void)
{
    const char *v = env_or("RHIFT_TEST_DEVICE_FLAGS", "");
    if (!v[0]) return 0;
    if (!strcmp(v, "legacy_barriers")) return RHIFT_DEVICE_FLAG_LEGACY_BARRIERS;
    fprintf(stderr, "%s: unknown RHIFT_TEST_DEVICE_FLAGS '%s'\n", g_test, v);
    exit(250);
}

static inline RhiftDeviceDesc device_desc(uint32_t adapter)
{
    RhiftDeviceDesc d;
    memset(&d, 0, sizeof d);
    d.size = sizeof d;
    d.flags = test_device_flags();
    d.adapter_index = adapter;
    return d;
}

/* H0b: which barrier model `dev` uses (caps ENHANCED_BARRIERS). Prints "barrier model: enhanced | legacy | native"
   (gate greps it); LEGACY_BARRIERS or a non-D3D12 backend must report caps bit 0. D3D12 legacy without the flag = the adapter lacks
   enhanced barriers: SKIP line with the reason. Always 2 checks. */
static inline void report_barrier_model(const RhiftApiV1 *a, RhiftInstance inst, RhiftDevice dev, uint32_t backend)
{
    RhiftDeviceCaps caps;
    memset(&caps, 0, sizeof caps);
    caps.size = sizeof caps;
    check_status(a->device_caps(inst, dev, &caps), RHIFT_OK, "device_caps (barrier model)", __LINE__);
    int enhanced = (caps.flags & RHIFT_CAPS_FLAG_ENHANCED_BARRIERS) != 0;
    int legacy_asked = (test_device_flags() & RHIFT_DEVICE_FLAG_LEGACY_BARRIERS) != 0;
    EXPECT_TRUE(!enhanced || (!legacy_asked && backend == RHIFT_BACKEND_D3D12));
    printf("  barrier model: %s\n", backend != RHIFT_BACKEND_D3D12 ? "native (not D3D12)" : enhanced ? "enhanced" : "legacy");
    if (!enhanced && !legacy_asked && backend == RHIFT_BACKEND_D3D12)
        printf("  SKIP enhanced barriers: adapter lacks OPTIONS12.EnhancedBarriersSupported (legacy path ran)\n");
}

#endif
