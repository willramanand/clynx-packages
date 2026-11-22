/* M1 step 1.2 GPU test: queues, submission serials, waits on a real backend, through rhift.h only (static lib or
   RHIFT_DLL). Default WARP (gate); RHIFT_TEST_ADAPTER=hw = first hardware adapter. Instance flags DEBUG | TEST_HOOKS
   (non-DEBUG fallback + SKIP line when the debug layer is missing). TEST_HOLD keeps a serial deterministically pending
   (the queue GPU-waits on a fence the library signals at the next plain submit / wait_idle / destroy). Covers: serials
   1, 2, ... monotonic; completed >= serial after a wait; never-issued serial -> INVALID_ARG; another device's queue ->
   WRONG_DEVICE; timeout 0 / short on a pending serial -> TIMEOUT; device_wait_idle; a blocked waiter on another
   thread; stale-event reuse; destroy with work pending; two simultaneous devices; 0 errors; clean live check.
   Backends: D3D12 (WARP / hw) and Vulkan (lavapipe on Linux, hw under -Hardware on Windows). */
#include "gpu_common.h"
#include "alloc_sweep.h"

static const RhiftApiV1 *api;

static RhiftSubmitDesc submit_desc(uint32_t flags)
{
    RhiftSubmitDesc d;
    memset(&d, 0, sizeof d);
    d.size = sizeof d;
    d.flags = flags;
    return d;
}

static void test_serials(RhiftInstance inst, RhiftDevice dev, RhiftQueue q)
{
    RhiftSubmitDesc sd = submit_desc(0);
    uint64_t done = 99, serial = 0;
    EXPECT(api->queue_serial_completed(inst, dev, q, &done), RHIFT_OK);
    EXPECT_TRUE(done == 0);
    for (uint64_t i = 1; i <= 100; i++) {
        EXPECT(api->queue_submit(inst, q, &sd, &serial), RHIFT_OK);
        EXPECT_TRUE(serial == i);
        if (i % 10 == 0) {
            EXPECT(api->queue_wait(inst, dev, q, serial, RHIFT_TIMEOUT_INFINITE), RHIFT_OK);
            EXPECT(api->queue_serial_completed(inst, dev, q, &done), RHIFT_OK);
            EXPECT_TRUE(done >= serial);
        }
    }
    EXPECT(api->queue_wait(inst, dev, q, 1, 0), RHIFT_OK);                         /* long done */
    EXPECT(api->queue_wait(inst, dev, q, 100, 5000000000ull), RHIFT_OK);           /* 5 s bound, already done */
    EXPECT(api->queue_wait(inst, dev, q, 101, 0), RHIFT_INVALID_ARG);              /* never issued */
    EXPECT(api->queue_wait(inst, dev, q, 0, 0), RHIFT_INVALID_ARG);
    EXPECT(api->queue_wait(inst, dev, q, UINT64_MAX, 0), RHIFT_INVALID_ARG);
    EXPECT(api->queue_submit(inst, q, &sd, &serial), RHIFT_OK);
    EXPECT_TRUE(serial == 101);
    EXPECT(api->queue_wait(inst, dev, q, 101, RHIFT_TIMEOUT_INFINITE), RHIFT_OK);
}

static void test_refusals(RhiftInstance inst, RhiftDevice dev, RhiftQueue q)
{
    RhiftQueue other = { 0 };
    uint64_t serial = 99;
    EXPECT(api->device_queue(inst, dev, RHIFT_QUEUE_COMPUTE, 0, &other), RHIFT_UNSUPPORTED);
    EXPECT(api->device_queue(inst, dev, RHIFT_QUEUE_COPY, 0, &other), RHIFT_UNSUPPORTED);
    EXPECT(api->device_queue(inst, dev, RHIFT_QUEUE_GRAPHICS, 1, &other), RHIFT_UNSUPPORTED);
    EXPECT(api->device_queue(inst, dev, 3, 0, &other), RHIFT_INVALID_ARG);
    EXPECT_TRUE(other.v == 0);
    RhiftQueue again;
    EXPECT(api->device_queue(inst, dev, RHIFT_QUEUE_GRAPHICS, 0, &again), RHIFT_OK);
    EXPECT_TRUE(again.v == q.v);
    RhiftSubmitDesc sd = submit_desc(0);
    RhiftFenceOp op;
    memset(&op, 0, sizeof op);
    sd.waits = &op; sd.wait_count = 1;
    EXPECT(api->queue_submit(inst, q, &sd, &serial), RHIFT_UNSUPPORTED);
    EXPECT_TRUE(serial == 0);
    sd = submit_desc(0); sd.signals = &op; sd.signal_count = 1;
    EXPECT(api->queue_submit(inst, q, &sd, &serial), RHIFT_UNSUPPORTED);
    RhiftSwapchain sc = { 1 };
    sd = submit_desc(0); sd.swapchains = &sc; sd.swapchain_count = 1;
    EXPECT(api->queue_submit(inst, q, &sd, &serial), RHIFT_INVALID_ARG); /* 1.10: checked; { 1 } is no swapchain */
    sd = submit_desc(0x80);
    EXPECT(api->queue_submit(inst, q, &sd, &serial), RHIFT_UNSUPPORTED);
    sd = submit_desc(0); sd.list_count = RHIFT_MAX_SUBMIT_LISTS + 1; sd.lists = (const RhiftCommandList *)&op;
    EXPECT(api->queue_submit(inst, q, &sd, &serial), RHIFT_INVALID_ARG);
    sd = submit_desc(0); sd.size = 8;
    EXPECT(api->queue_submit(inst, q, &sd, &serial), RHIFT_INVALID_ARG);
}

/* Held serial: pending (timeout 0 and short), then released by the next plain submit; repeated so the pooled wait
   events are reused after timed-out waits. */
static void test_pending(RhiftInstance inst, RhiftDevice dev, RhiftQueue q)
{
    RhiftSubmitDesc plain = submit_desc(0), hold = submit_desc(RHIFT_SUBMIT_FLAG_TEST_HOLD);
    uint64_t held = 0, next = 0, done = 99;
    for (int round = 0; round < 20; round++) {
        EXPECT(api->queue_submit(inst, q, &hold, &held), RHIFT_OK);
        EXPECT(api->queue_wait(inst, dev, q, held, 0), RHIFT_TIMEOUT);
        EXPECT(api->queue_wait(inst, dev, q, held, 2000000), RHIFT_TIMEOUT); /* 2 ms */
        EXPECT(api->queue_serial_completed(inst, dev, q, &done), RHIFT_OK);
        EXPECT_TRUE(done < held);
        EXPECT(api->queue_submit(inst, q, &plain, &next), RHIFT_OK); /* releases the hold */
        EXPECT_TRUE(next == held + 1);
        EXPECT(api->queue_wait(inst, dev, q, held, RHIFT_TIMEOUT_INFINITE), RHIFT_OK);
        EXPECT(api->queue_wait(inst, dev, q, next, RHIFT_TIMEOUT_INFINITE), RHIFT_OK);
        EXPECT(api->queue_serial_completed(inst, dev, q, &done), RHIFT_OK);
        EXPECT_TRUE(done >= next);
    }
    /* device_wait_idle releases a held serial instead of hanging. */
    EXPECT(api->queue_submit(inst, q, &hold, &held), RHIFT_OK);
    EXPECT(api->queue_wait(inst, dev, q, held, 0), RHIFT_TIMEOUT);
    EXPECT(api->device_wait_idle(inst, dev), RHIFT_OK);
    EXPECT(api->queue_wait(inst, dev, q, held, 0), RHIFT_OK);
    EXPECT(api->device_wait_idle(inst, dev), RHIFT_OK); /* idle queue */
}

typedef struct Waiter {
    RhiftInstance inst;
    RhiftDevice dev;
    RhiftQueue q;
    uint64_t serial;
    RhiftStatus status;
} Waiter;

static void waiter_main(void *p)
{
    Waiter *w = (Waiter *)p;
    w->status = api->queue_wait(w->inst, w->dev, w->q, w->serial, RHIFT_TIMEOUT_INFINITE);
    /* sweep: an early failure (OUT_OF_MEMORY) is recorded now, before the main thread's "still blocked" check */
    if (g_sweeping && w->status != RHIFT_OK) EXPECT(w->status, RHIFT_OK);
}

/* Blocked infinite waits on 16 other threads return once the next plain submit releases the hold (H0f: more
   concurrent waiters than D3D12's old 8-event pool; the pool grows, every waiter OK). */
static void test_blocked_waiters(RhiftInstance inst, RhiftDevice dev, RhiftQueue q)
{
    RhiftSubmitDesc plain = submit_desc(0), hold = submit_desc(RHIFT_SUBMIT_FLAG_TEST_HOLD);
    uint64_t held = 0, next = 0;
    EXPECT(api->queue_submit(inst, q, &hold, &held), RHIFT_OK);
    enum { N = 16 };
    Waiter w[N];
    GpuThread th[N];
    int started[N];
    for (int i = 0; i < N; i++) {
        memset(&w[i], 0, sizeof w[i]);
        w[i].inst = inst; w[i].dev = dev; w[i].q = q; w[i].serial = held; w[i].status = -1;
        started[i] = gpu_thread_start(&th[i], waiter_main, &w[i]);
        EXPECT_TRUE(started[i]);
    }
    gpu_sleep_ms(100);
    int early = 0;
    for (int i = 0; i < N; i++) early += started[i] && gpu_thread_done(&th[i]);
    EXPECT_TRUE(early == 0); /* still blocked on the held serial */
    EXPECT(api->queue_submit(inst, q, &plain, &next), RHIFT_OK);
    for (int i = 0; i < N; i++) {
        if (!started[i]) continue;
        int joined = gpu_thread_join(&th[i], 10000);
        EXPECT_TRUE(joined);
        if (joined) EXPECT(w[i].status, RHIFT_OK);
    }
}

/* live: device_destroy logs a live-object check (D3D12: DEBUG only; Vulkan: always). shared: two devices on one
   adapter share one native device (D3D12: one ID3D12Device per adapter, checked at the last destroy); Vulkan opens a
   VkDevice per RhiftDevice, so each destroy logs its own check. */
static void test_two_devices(RhiftInstance inst, uint32_t adapter, int live, int shared)
{
    RhiftDeviceDesc dd = device_desc(adapter);
    RhiftDevice a = { 0 }, b = { 0 };
    RhiftQueue qa, qb;
    int live_before = g_log.live_lines;
    EXPECT(api->device_create(inst, &dd, &a), RHIFT_OK);
    EXPECT(api->device_create(inst, &dd, &b), RHIFT_OK);
    EXPECT(api->device_queue(inst, a, RHIFT_QUEUE_GRAPHICS, 0, &qa), RHIFT_OK);
    EXPECT(api->device_queue(inst, b, RHIFT_QUEUE_GRAPHICS, 0, &qb), RHIFT_OK);
    EXPECT_TRUE(qa.v != qb.v);
    RhiftSubmitDesc sd = submit_desc(0);
    uint64_t sa = 0, sb = 0;
    EXPECT(api->queue_submit(inst, qa, &sd, &sa), RHIFT_OK);
    EXPECT(api->queue_submit(inst, qa, &sd, &sa), RHIFT_OK);
    EXPECT(api->queue_submit(inst, qb, &sd, &sb), RHIFT_OK);
    EXPECT_TRUE(sa == 2 && sb == 1); /* per-queue timelines */
    /* The other device's queue: WRONG_DEVICE, never a silent wait on the wrong timeline. */
    EXPECT(api->queue_wait(inst, a, qb, 1, 0), RHIFT_WRONG_DEVICE);
    EXPECT(api->queue_wait(inst, b, qa, 1, 0), RHIFT_WRONG_DEVICE);
    uint64_t done = 99;
    EXPECT(api->queue_serial_completed(inst, a, qb, &done), RHIFT_WRONG_DEVICE);
    EXPECT_TRUE(done == 0);
    EXPECT(api->queue_wait(inst, a, qa, 2, RHIFT_TIMEOUT_INFINITE), RHIFT_OK);
    EXPECT(api->queue_wait(inst, b, qb, 1, RHIFT_TIMEOUT_INFINITE), RHIFT_OK);
    /* A held serial on one device does not block the other. */
    RhiftSubmitDesc hold = submit_desc(RHIFT_SUBMIT_FLAG_TEST_HOLD);
    EXPECT(api->queue_submit(inst, qa, &hold, &sa), RHIFT_OK);
    EXPECT(api->queue_submit(inst, qb, &sd, &sb), RHIFT_OK);
    EXPECT(api->queue_wait(inst, b, qb, sb, RHIFT_TIMEOUT_INFINITE), RHIFT_OK);
    EXPECT(api->queue_wait(inst, a, qa, sa, 0), RHIFT_TIMEOUT);
    /* Destroy a with its held serial pending (bounded wait releases it), then b. */
    EXPECT(api->device_destroy(inst, a), RHIFT_OK);
    if (live) {
        EXPECT_TRUE(g_log.live_lines == live_before + (shared ? 0 : 1));
        if (!shared) EXPECT_TRUE(strstr(g_log.live, ": 0 leaked (") != NULL);
    }
    EXPECT(api->queue_wait(inst, a, qa, 1, 0), RHIFT_STALE_HANDLE);
    EXPECT(api->queue_submit(inst, qa, &sd, &sa), RHIFT_STALE_HANDLE);
    EXPECT(api->queue_submit(inst, qb, &sd, &sb), RHIFT_OK);
    EXPECT(api->device_destroy(inst, b), RHIFT_OK);
    if (live) {
        EXPECT_TRUE(g_log.live_lines == live_before + (shared ? 1 : 2));
        EXPECT_TRUE(strstr(g_log.live, ": 0 leaked (") != NULL);
    }
}

/* H.2a: device_destroy while another thread sits in queue_wait(INFINITE) on a held serial. Destroy marks the device
   dying, flushes the hold (the waiter returns OK) and waits for the in-call count before freeing: OK, no hang. */
static void test_destroy_during_wait(RhiftInstance inst, uint32_t adapter)
{
    RhiftDeviceDesc dd = device_desc(adapter);
    RhiftDevice dev = { 0 };
    RhiftQueue q = { 0 };
    EXPECT(api->device_create(inst, &dd, &dev), RHIFT_OK);
    EXPECT(api->device_queue(inst, dev, RHIFT_QUEUE_GRAPHICS, 0, &q), RHIFT_OK);
    RhiftSubmitDesc hold = submit_desc(RHIFT_SUBMIT_FLAG_TEST_HOLD);
    uint64_t held = 0;
    EXPECT(api->queue_submit(inst, q, &hold, &held), RHIFT_OK);
    Waiter w;
    memset(&w, 0, sizeof w);
    w.inst = inst; w.dev = dev; w.q = q; w.serial = held; w.status = -1;
    GpuThread th;
    int started = gpu_thread_start(&th, waiter_main, &w);
    EXPECT_TRUE(started);
    gpu_sleep_ms(100);
    EXPECT_TRUE(started && !gpu_thread_done(&th)); /* parked on the held serial */
    double t0 = now_ms();
    EXPECT(api->device_destroy(inst, dev), RHIFT_OK);
    double ms = now_ms() - t0;
    EXPECT_TRUE(ms < 5000.0); /* released by the flush, not the 10 s bound */
    if (started) {
        int joined = gpu_thread_join(&th, 10000);
        EXPECT_TRUE(joined);
        if (joined) EXPECT(w.status, RHIFT_OK);
    }
    EXPECT(api->queue_wait(inst, dev, q, held, 0), RHIFT_STALE_HANDLE);
    printf("  device_destroy during queue_wait: %.1f ms\n", ms);
}

static void test_device(RhiftInstance inst, uint32_t adapter, int live, int shared)
{
    RhiftDeviceDesc dd = device_desc(adapter);
    RhiftDevice dev = { 0 };
    RhiftQueue q = { 0 };
    int live_before = g_log.live_lines;
    EXPECT(api->device_create(inst, &dd, &dev), RHIFT_OK);
    EXPECT(api->device_queue(inst, dev, RHIFT_QUEUE_GRAPHICS, 0, &q), RHIFT_OK);
    EXPECT_TRUE(q.v != 0);
    double t0 = now_ms();
    test_serials(inst, dev, q);
    test_refusals(inst, dev, q);
    test_pending(inst, dev, q);
    test_blocked_waiters(inst, dev, q);
    printf("  queue suite on one device: %.1f ms\n", now_ms() - t0);
    /* Destroy with a held serial still pending: bounded, no hang, clean live check. */
    RhiftSubmitDesc hold = submit_desc(RHIFT_SUBMIT_FLAG_TEST_HOLD);
    uint64_t held = 0;
    EXPECT(api->queue_submit(inst, q, &hold, &held), RHIFT_OK);
    EXPECT(api->device_destroy(inst, dev), RHIFT_OK);
    if (live) {
        EXPECT_TRUE(g_log.live_lines == live_before + 1);
        EXPECT_TRUE(strstr(g_log.live, ": 0 leaked (") != NULL);
    }
    EXPECT(api->queue_wait(inst, dev, q, 1, 0), RHIFT_STALE_HANDLE);
    test_two_devices(inst, adapter, live, shared);
    test_destroy_during_wait(inst, adapter);
}

/* H.2e alloc sweep bodies (alloc_sweep.h): each part on the sweep's device (its graphics queue) or adapter. */
static RhiftQueue sweep_queue(RhiftInstance inst, RhiftDevice dev)
{
    RhiftQueue q = { 0 };
    EXPECT(api->device_queue(inst, dev, RHIFT_QUEUE_GRAPHICS, 0, &q), RHIFT_OK);
    return q;
}
static void sweep_serials(RhiftInstance inst, RhiftDevice dev) { test_serials(inst, dev, sweep_queue(inst, dev)); }
static void sweep_refusals(RhiftInstance inst, RhiftDevice dev) { test_refusals(inst, dev, sweep_queue(inst, dev)); }
static void sweep_pending(RhiftInstance inst, RhiftDevice dev) { test_pending(inst, dev, sweep_queue(inst, dev)); }
static void sweep_waiters(RhiftInstance inst, RhiftDevice dev)
{
    test_blocked_waiters(inst, dev, sweep_queue(inst, dev));
}
static void sweep_held_destroy(RhiftInstance inst, RhiftDevice dev)
{
    /* destroy with a held serial pending (as test_device), on a second device of the sweep's adapter */
    (void)dev;
    RhiftDeviceDesc dd = device_desc(g_sweep_adapter);
    RhiftDevice d2 = { 0 };
    EXPECT(api->device_create(inst, &dd, &d2), RHIFT_OK);
    RhiftQueue q = sweep_queue(inst, d2);
    RhiftSubmitDesc hold = submit_desc(RHIFT_SUBMIT_FLAG_TEST_HOLD);
    uint64_t held = 0;
    EXPECT(api->queue_submit(inst, q, &hold, &held), RHIFT_OK);
    EXPECT(api->device_destroy(inst, d2), RHIFT_OK);
}
static void sweep_two_devices(RhiftInstance inst, RhiftDevice dev)
{
    (void)dev;
    test_two_devices(inst, g_sweep_adapter, 0, 0);
}
static void sweep_destroy_during_wait(RhiftInstance inst, RhiftDevice dev)
{
    (void)dev;
    test_destroy_during_wait(inst, g_sweep_adapter);
}

int main(void)
{
    g_test = "gpu_queue";
    gpu_log_init();
    setvbuf(stdout, NULL, _IONBF, 0);
    EXPECT(rhift_get_api(RHIFT_API_VERSION_1, &api), RHIFT_OK);
    if (!api) return 255;
    uint32_t backend = test_backend();
    int hw = test_wants_hw();

    RhiftInstanceDesc d = instance_desc(backend, RHIFT_INSTANCE_FLAG_DEBUG | RHIFT_INSTANCE_FLAG_TEST_HOOKS);
    RhiftInstance inst = NULL;
    RhiftStatus s = api->instance_create(&d, &inst);
    int debug = s == RHIFT_OK;
    if (s == RHIFT_UNSUPPORTED) {
        printf("  SKIP debug: DEBUG instance unsupported (debug layer not installed?); retry without\n");
        d = instance_desc(backend, RHIFT_INSTANCE_FLAG_TEST_HOOKS);
        s = api->instance_create(&d, &inst);
    }
    EXPECT(s, RHIFT_OK);
    if (s != RHIFT_OK) {
        fprintf(stderr, "gpu_queue: instance_create failed (%d); %d checks, %d failed\n", s, g_run, g_failed);
        return g_failed ? (g_failed > 200 ? 200 : g_failed) : 1;
    }

    if (sweep_env_on("RHIFT_TEST_ALLOC_SWEEP")) {
        EXPECT(api->instance_destroy(inst), RHIFT_OK);
        static const char *const names[] = { "serials", "refusals", "pending", "blocked_waiters", "held_destroy",
                                             "two_devices", "destroy_during_wait" };
        static const SweepBody bodies[] = { sweep_serials, sweep_refusals, sweep_pending,
                                            sweep_waiters, sweep_held_destroy, sweep_two_devices,
                                            sweep_destroy_during_wait };
        g_sweep_unreached_ok = 1; /* waits: D3D12 wait event allocated only when the fence is not done yet */
        int f = sweep_all(api, backend, (debug ? RHIFT_INSTANCE_FLAG_DEBUG : 0) | RHIFT_INSTANCE_FLAG_TEST_HOOKS, hw,
                          names, bodies, 7);
        return g_failed ? (g_failed > 200 ? 200 : g_failed) : f;
    }
    uint32_t adapter = pick_adapter(api, inst, hw);
    int ran = adapter != UINT32_MAX;
    if (ran) {
        RhiftAdapterInfo info;
        memset(&info, 0, sizeof info);
        info.size = sizeof info;
        api->adapter_info(inst, adapter, &info);
        printf("  testing adapter %u: %s\n", adapter, info.name);
        test_device(inst, adapter, debug || backend == RHIFT_BACKEND_VULKAN, backend == RHIFT_BACKEND_D3D12);
    } else {
        printf("  SKIP queue: no %s adapter\n", hw ? "hardware" : "software");
    }
    EXPECT(api->instance_destroy(inst), RHIFT_OK);

    int errors, warnings;
    gpu_log_counts(&errors, &warnings);
    EXPECT_TRUE(errors == 0);
    EXPECT_TRUE(g_log.bad_lines == 0);
    printf("gpu_queue: %d checks, %d failed (backend %s, adapter %s, debug %s, device %s, %d errors, %d warnings)\n",
           g_run, g_failed, backend == RHIFT_BACKEND_D3D12 ? "d3d12" : "vulkan", hw ? "hw" : "warp",
           debug ? "on" : "off", ran ? "ran" : "skipped", errors, warnings);
    if (g_log.live_lines) printf("  last live check: %s\n", g_log.live);
    return g_failed > 200 ? 200 : g_failed;
}
