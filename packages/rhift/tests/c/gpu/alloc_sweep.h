/* H.2e host-allocator failure sweep for the GPU tests (RHIFT_TEST_ALLOC_SWEEP=1; abi_test.c has the NONE twin).
   Each scenario runs on its own instance + device through a counting allocator: once clean (total = allocation calls),
   then for n = 1 .. total once with call n failing and once with every call from n on failing. Per run: the injected
   call happened, the first status that differs from the clean run is OUT_OF_MEMORY (later cascades on objects never
   made are expected), no trap, allocs == frees after instance_destroy, and a live-object check (D3D12 DEBUG, Vulkan
   always) reports 0 leaked. ERROR lines are allowed (an out-of-memory result may log one). Include after
   gpu_common.h. RHIFT_TEST_SWEEP_VERBOSE=1 prints each run before it starts (to find a run that traps). */
#ifndef RHIFT_ALLOC_SWEEP_H
#define RHIFT_ALLOC_SWEEP_H

#ifdef _WIN32
#include <malloc.h>
#define SWEEP_INC(p) InterlockedIncrement(p)
#else
#define SWEEP_INC(p) __atomic_add_fetch(p, 1, __ATOMIC_SEQ_CST)
#endif

static volatile long s_fail_at, s_calls, s_allocs, s_frees;
static int s_sticky, s_dev_line, s_dev_got, s_dev_want;
static long s_dev_calls;

static void *sweep_alloc(void *user, size_t size, size_t alignment)
{
    (void)user;
    long call = SWEEP_INC(&s_calls);
    if (s_fail_at && (call == s_fail_at || (s_sticky && call > s_fail_at))) return NULL;
#ifdef _WIN32
    void *p = _aligned_malloc(size, alignment);
#else
    void *p = NULL;
    if (posix_memalign(&p, alignment < sizeof(void *) ? sizeof(void *) : alignment, size)) p = NULL;
#endif
    if (p) SWEEP_INC(&s_allocs);
    return p;
}

static void sweep_free(void *user, void *ptr)
{
    (void)user;
    SWEEP_INC(&s_frees);
#ifdef _WIN32
    _aligned_free(ptr);
#else
    free(ptr);
#endif
}

static int sweep_hook(RhiftStatus got, RhiftStatus want, int line)
{
    if (got != want && !s_dev_line) {
        s_dev_line = line;
        s_dev_got = got;
        s_dev_want = want;
        s_dev_calls = s_calls;
    }
    return 1;
}

static int sweep_env_on(const char *name) { return !strcmp(env_or(name, "0"), "1"); }

typedef void (*SweepBody)(RhiftInstance inst, RhiftDevice dev);

/* One run: instance (with `flags`) + device on the wanted adapter + body + destroys. Returns the failure reason, or
   NULL. */
static const char *sweep_run(const RhiftApiV1 *a, uint32_t backend, uint32_t flags, int hw, SweepBody body, long n)
{
    s_dev_line = 0;
    s_calls = 0;
    s_allocs = s_frees = 0;
    s_fail_at = n;
    int live_before = g_log.live_lines;
    RhiftInstanceDesc d = instance_desc(backend, flags);
    d.alloc_fn = sweep_alloc;
    d.free_fn = sweep_free;
    RhiftInstance inst = NULL;
    EXPECT(a->instance_create(&d, &inst), RHIFT_OK);
    if (inst) {
        uint32_t adapter = pick_adapter(a, inst, hw);
        EXPECT_TRUE(adapter != UINT32_MAX);
        RhiftDeviceDesc dd = device_desc(adapter);
        RhiftDevice dev = { 0 };
        EXPECT(a->device_create(inst, &dd, &dev), RHIFT_OK);
        if (dev.v) body(inst, dev);
        EXPECT(a->device_destroy(inst, dev), RHIFT_OK);
        EXPECT(a->instance_destroy(inst), RHIFT_OK);
    }
    s_fail_at = 0;
    if (n && s_calls < n) return "injected call never made (path differs before it)";
    if (s_dev_line && s_dev_calls < n) return "deviation before the injected call";
    if (s_dev_line && s_dev_got != RHIFT_OUT_OF_MEMORY) return "first deviation not OUT_OF_MEMORY";
    if (s_allocs != s_frees) return "allocs != frees (leak / double free)";
    if (g_log.live_lines != live_before && !strstr(g_log.live, ": 0 leaked (")) return "live-object check: leaked";
    return NULL;
}

/* Sweeps every body; prints "<test> alloc sweep: R runs, F failed" (gate-parsed) and returns F. */
static int sweep_all(const RhiftApiV1 *a, uint32_t backend, uint32_t flags, int hw, const char *const *names,
                     const SweepBody *bodies, int count)
{
    int verbose = sweep_env_on("RHIFT_TEST_SWEEP_VERBOSE"), runs = 0, failed = 0;
    g_check_hook = sweep_hook;
    for (int i = 0; i < count; i++) {
        double t0 = now_ms();
        s_sticky = 0;
        const char *why = sweep_run(a, backend, flags, hw, bodies[i], 0);
        long total = s_calls;
        if (why || s_dev_line || total <= 0) {
            fprintf(stderr, "%s sweep FAIL %s clean run: %s, line %d -> %d want %d, %ld calls\n", g_test, names[i],
                    why ? why : "deviation", s_dev_line, s_dev_got, s_dev_want, total);
            failed++;
            continue;
        }
        for (int sticky = 0; sticky < 2; sticky++) {
            int scen_failed = 0, absorbed = 0;
            s_sticky = sticky;
            for (long n = 1; n <= total; n++) {
                if (verbose) fprintf(stderr, "  sweep %s %s n=%ld/%ld\n", names[i], sticky ? "from" : "at", n, total);
                why = sweep_run(a, backend, flags, hw, bodies[i], n);
                runs++;
                if (!s_dev_line) absorbed++;
                if (why) {
                    if (scen_failed++ < 5)
                        fprintf(stderr, "%s sweep FAIL %s %s n=%ld: %s: line %d -> %d want %d, allocs %ld frees %ld\n",
                                g_test, names[i], sticky ? "from" : "at", n, why, s_dev_line, s_dev_got, s_dev_want,
                                s_allocs, s_frees);
                    failed++;
                }
            }
            printf("  sweep %s (fail %s n): %ld allocation calls, %d failed runs, %d absorbed (no status changed)\n",
                   names[i], sticky ? "from" : "at", total, scen_failed, absorbed);
        }
        s_sticky = 0;
        printf("  sweep %s: %.0f ms\n", names[i], now_ms() - t0);
    }
    g_check_hook = NULL;
    printf("%s alloc sweep: %d runs, %d failed\n", g_test, runs, failed);
    return failed > 200 ? 200 : failed;
}

#endif
