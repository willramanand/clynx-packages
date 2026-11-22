/* H.2e host-allocator failure sweep for the GPU tests (RHIFT_TEST_ALLOC_SWEEP=1; abi_test.c has the NONE twin).
   Each scenario runs on its own instance + device through a counting allocator: once clean (total = allocation calls),
   then for n = 1 .. total once with call n failing and once with every call from n on failing. Per run: the injected
   call happened, the first status that differs from the clean run is OUT_OF_MEMORY (later cascades on objects never
   made are expected), no trap, allocs == frees after instance_destroy, every live-object check line of the run
   (D3D12 DEBUG, Vulkan always; the clean run must log one) reports 0 leaked, and no D3D12 debug-layer
   deleted-while-in-use message. ERROR lines are allowed (an out-of-memory result may log one). Include after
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
static int s_unreached;
/* Set while sweep_all runs: suites shrink their bulk loops and check each call (so the first deviation is the call's
   own status). g_sweep_adapter = the adapter of the running sweep_run (bodies that make their own device). */
static int g_sweeping;
static uint32_t g_sweep_adapter;
/* Bit i set: body i is swept sparsely (bulk loops past a growth point, e.g. 5000 views: a dense sweep is quadratic).
   Sparse = the first and the last call of each (size, alignment) shape in the clean run: each distinct allocation site
   at its first use and at its last (a site that grows a chain, e.g. a descriptor heap past its first block, has its
   last call past the growth point). */
static unsigned g_sweep_sparse;
static uint32_t g_sweep_max_objects; /* nonzero: the sweep instances' max_objects */
#define SWEEP_SHAPES_MAX 65536
static size_t s_shape[SWEEP_SHAPES_MAX];
static int s_record;
/* Set by a suite whose allocation count depends on GPU timing (D3D12 queue_wait allocates its wait event only when the
   fence is not done yet: queue, present): a run whose injected call is never made is "unreached", not a failure,
   unless a status differs. Elsewhere such a run fails (the path differs before call n). */
static int g_sweep_unreached_ok;

static void *sweep_alloc(void *user, size_t size, size_t alignment)
{
    (void)user;
    long call = SWEEP_INC(&s_calls);
    if (s_record && call <= SWEEP_SHAPES_MAX) s_shape[call - 1] = size * 64 + (alignment & 63);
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
    int live_before = g_log.live_lines, leaked_before = g_log.live_leaked, deleted_before = g_log.in_use_deleted;
    RhiftInstanceDesc d = instance_desc(backend, flags);
    if (g_sweep_max_objects) d.max_objects = g_sweep_max_objects;
    d.alloc_fn = sweep_alloc;
    d.free_fn = sweep_free;
    RhiftInstance inst = NULL;
    EXPECT(a->instance_create(&d, &inst), RHIFT_OK);
    if (inst) {
        uint32_t adapter = pick_adapter(a, inst, hw);
        EXPECT_TRUE(adapter != UINT32_MAX);
        g_sweep_adapter = adapter;
        RhiftDeviceDesc dd = device_desc(adapter);
        RhiftDevice dev = { 0 };
        EXPECT(a->device_create(inst, &dd, &dev), RHIFT_OK);
        if (dev.v) body(inst, dev);
        EXPECT(a->device_destroy(inst, dev), RHIFT_OK);
        EXPECT(a->instance_destroy(inst), RHIFT_OK);
    }
    s_fail_at = 0;
    s_unreached = n && s_calls < n;
    if (s_unreached && !g_sweep_unreached_ok) return "injected call never made (path differs before it)";
    if (s_unreached && s_dev_line) return "injected call never made, yet a status differs (path not deterministic)";
    if (s_dev_line && s_dev_calls < n) return "deviation before the injected call";
    if (s_dev_line && s_dev_got != RHIFT_OUT_OF_MEMORY) return "first deviation not OUT_OF_MEMORY";
    if (s_allocs != s_frees) return "allocs != frees (leak / double free)";
    int live_lines = g_log.live_lines - live_before;
    /* Every live-object line of the run (one per native device: two_devices, held_destroy make more than one), not
       only the last. */
    if (g_log.live_leaked != leaked_before) return "live-object check: leaked";
    if (g_log.in_use_deleted != deleted_before) return "debug layer: object deleted while in use";
    if (!n && !live_lines && (backend == RHIFT_BACKEND_VULKAN || (flags & RHIFT_INSTANCE_FLAG_DEBUG)))
        return "clean run logged no live-object check line (leak oracle blind)";
    return NULL;
}

/* Sweeps every body; prints "<test> alloc sweep: R runs, F failed" (gate-parsed) and returns F. */
static int sweep_all(const RhiftApiV1 *a, uint32_t backend, uint32_t flags, int hw, const char *const *names,
                     const SweepBody *bodies, int count)
{
    int verbose = sweep_env_on("RHIFT_TEST_SWEEP_VERBOSE"), runs = 0, failed = 0;
    g_check_hook = sweep_hook;
    g_sweeping = 1;
    for (int i = 0; i < count; i++) {
        double t0 = now_ms();
        s_sticky = 0;
        s_record = 1;
        const char *why = sweep_run(a, backend, flags, hw, bodies[i], 0);
        s_record = 0;
        long total = s_calls;
        int sparse = (g_sweep_sparse >> i) & 1, picked = 0;
        static unsigned char pick[SWEEP_SHAPES_MAX + 1];
        static size_t seen[SWEEP_SHAPES_MAX];
        long last = total < SWEEP_SHAPES_MAX ? total : SWEEP_SHAPES_MAX;
        for (long n = 1; n <= last; n++) pick[n] = (unsigned char)!sparse;
        for (int pass = 0; sparse && pass < 2; pass++) { /* 0: first call of each shape; 1: last call of each shape */
            int nseen = 0;
            for (long k = 1; k <= last; k++) {
                long n = pass ? last + 1 - k : k;
                int fresh = 1;
                for (int j = 0; fresh && j < nseen; j++) fresh = seen[j] != s_shape[n - 1];
                if (fresh) {
                    seen[nseen++] = s_shape[n - 1];
                    pick[n] = 1;
                }
            }
        }
        for (long n = 1; n <= last; n++) picked += pick[n];
        if (sparse) printf("  sweep %s: sparse, %d of %ld calls (first + last call per allocation shape)\n", names[i],
                           picked, total);
        if (why || s_dev_line || total <= 0) {
            fprintf(stderr, "%s sweep FAIL %s clean run: %s, line %d -> %d want %d, %ld calls\n", g_test, names[i],
                    why ? why : "deviation", s_dev_line, s_dev_got, s_dev_want, total);
            failed++;
            continue;
        }
        for (int sticky = 0; sticky < 2; sticky++) {
            int scen_failed = 0, absorbed = 0, unreached = 0;
            s_sticky = sticky;
            for (long n = 1; n <= total; n++) {
                if (sparse && (n > SWEEP_SHAPES_MAX || !pick[n])) continue;
                if (verbose) fprintf(stderr, "  sweep %s %s n=%ld/%ld\n", names[i], sticky ? "from" : "at", n, total);
                why = sweep_run(a, backend, flags, hw, bodies[i], n);
                runs++;
                if (s_unreached) unreached++;
                else if (!s_dev_line) absorbed++;
                if (why) {
                    if (scen_failed++ < 5)
                        fprintf(stderr, "%s sweep FAIL %s %s n=%ld: %s: line %d -> %d want %d, allocs %ld frees %ld\n",
                                g_test, names[i], sticky ? "from" : "at", n, why, s_dev_line, s_dev_got, s_dev_want,
                                s_allocs, s_frees);
                    failed++;
                }
            }
            printf("  sweep %s (fail %s n): %ld allocation calls, %d failed runs, %d absorbed (no status changed), "
                   "%d unreached\n", names[i], sticky ? "from" : "at", total, scen_failed, absorbed, unreached);
        }
        s_sticky = 0;
        printf("  sweep %s: %.0f ms\n", names[i], now_ms() - t0);
    }
    g_check_hook = NULL;
    g_sweeping = 0;
    printf("%s alloc sweep: %d runs, %d failed\n", g_test, runs, failed);
    return failed > 200 ? 200 : failed;
}

#endif
