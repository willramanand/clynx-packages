/* M1 step 1.1 GPU test: instance + adapter snapshot + device open / caps / close on a real backend, through rhift.h
   only (static lib or RHIFT_DLL). Default WARP (gate); RHIFT_TEST_ADAPTER=hw = first hardware adapter. Under DEBUG:
   zero debug-layer ERROR lines, and device_destroy's live-object check reports 0 leaked (Vulkan: own object counts
   always, the validation layer's report too under DEBUG). Backend differences checked here are ABI facts: D3D12
   always lists WARP once, last, LUID always valid; Vulkan lists 0..n software (CPU) devices, sorted last, and a
   LUID only where the driver has one (Windows). Order: the DEBUG instance
   comes first (the debug layer is process-global; enabling it after a device exists removes that device). */
#include "gpu_common.h"

static const RhiftApiV1 *api;

static void test_adapters(RhiftInstance inst, uint32_t backend)
{
    uint32_t n = 0;
    EXPECT(api->adapter_count(inst, &n), RHIFT_OK);
    EXPECT_TRUE(n >= 1);
    int software = 0;
    for (uint32_t i = 0; i < n; i++) {
        RhiftAdapterInfo info;
        memset(&info, 0xcc, sizeof info);
        info.size = sizeof info;
        EXPECT(api->adapter_info(inst, i, &info), RHIFT_OK);
        EXPECT_TRUE(info.size == sizeof info && (info.flags & ~RHIFT_ADAPTER_FLAG_T0) == 0 && info.reserved1 == 0);
        static const uint8_t zero[16] = { 0 };
        if (backend == RHIFT_BACKEND_D3D12) {
            EXPECT_TRUE(info.luid_valid == 1);
            EXPECT_TRUE(info.uuid_valid == 0 && !memcmp(info.uuid, zero, sizeof info.uuid));
        } else {
            EXPECT_TRUE(info.luid_valid == 1 || (info.luid_valid == 0 && !memcmp(info.luid, zero, sizeof info.luid)));
            EXPECT_TRUE(info.uuid_valid == 1); /* VkPhysicalDeviceIDProperties::deviceUUID: always set */
        }
        if (backend == RHIFT_BACKEND_D3D12 && info.type == RHIFT_ADAPTER_TYPE_SOFTWARE)
            EXPECT_TRUE(info.flags & RHIFT_ADAPTER_FLAG_T0); /* WARP meets T0 */
        EXPECT_TRUE(info.name[0] != 0 && memchr(info.name, 0, sizeof info.name) != NULL);
        /* type = kind only (UNKNOWN: D3D12 no FL11_0 probe device, Vulkan VIRTUAL_GPU / OTHER); usable = FLAG_T0. */
        EXPECT_TRUE(info.type <= RHIFT_ADAPTER_TYPE_DISCRETE);
        printf("  adapter %u: %s [%s%s] vendor 0x%04x device 0x%04x vram %llu MiB driver 0x%016llx luid %02x%02x%02x%02x%02x%02x%02x%02x\n",
               i, info.name, adapter_type_name(info.type), (info.flags & RHIFT_ADAPTER_FLAG_T0) ? ", T0" : ", not T0",
               info.vendor_id, info.device_id,
               (unsigned long long)(info.vram_bytes >> 20), (unsigned long long)info.driver_version, info.luid[7],
               info.luid[6], info.luid[5], info.luid[4], info.luid[3], info.luid[2], info.luid[1], info.luid[0]);
        if (info.type == RHIFT_ADAPTER_TYPE_SOFTWARE) {
            software++;
            if (backend == RHIFT_BACKEND_D3D12) /* WARP: Microsoft Basic Render Driver */
                EXPECT_TRUE(info.vendor_id == 0x1414 && i == n - 1);
        } else {
            EXPECT_TRUE(software == 0); /* hardware first (high-performance order), software last */
        }
    }
    if (backend == RHIFT_BACKEND_D3D12) EXPECT_TRUE(software == 1);
    /* Short (older host) out struct: prefix only, the next field untouched. */
    RhiftAdapterInfo full, info;
    memset(&full, 0, sizeof full);
    full.size = sizeof full;
    EXPECT(api->adapter_info(inst, n - 1, &full), RHIFT_OK);
    memset(&info, 0xcc, sizeof info);
    info.size = 8;
    EXPECT(api->adapter_info(inst, n - 1, &info), RHIFT_OK);
    EXPECT_TRUE(info.size == 8 && info.type == full.type && info.vendor_id == 0xccccccccu);
    info.size = sizeof info;
    EXPECT(api->adapter_info(inst, n, &info), RHIFT_INVALID_ARG);
}

/* live_check: device_destroy must log one clean "live-object check" line (D3D12: DEBUG only; Vulkan: always). */
static void test_device(RhiftInstance inst, uint32_t adapter, int live_check, uint32_t backend)
{
    RhiftDeviceDesc dd = device_desc(adapter);
    RhiftDevice dev = { 0 };
    uint32_t n = 0;
    api->adapter_count(inst, &n);

    /* Refusals first: nothing native is created. */
    dd.adapter_index = n;
    EXPECT(api->device_create(inst, &dd, &dev), RHIFT_INVALID_ARG);
    dd = device_desc(adapter); dd.features = 1;
    EXPECT(api->device_create(inst, &dd, &dev), RHIFT_UNSUPPORTED);
    dd = device_desc(adapter); dd.mode = RHIFT_DEVICE_MODE_ADOPT;
    EXPECT(api->device_create(inst, &dd, &dev), RHIFT_UNSUPPORTED);
    EXPECT_TRUE(dev.v == 0);

    /* Open / caps / close twice: re-open after close works and each close's live check is clean. */
    for (int round = 0; round < 2; round++) {
        int live_before = g_log.live_lines;
        dd = device_desc(adapter);
        double t0 = now_ms();
        EXPECT(api->device_create(inst, &dd, &dev), RHIFT_OK);
        double t1 = now_ms();
        EXPECT_TRUE(dev.v != 0);
        RhiftDeviceCaps caps;
        memset(&caps, 0xcc, sizeof caps);
        caps.size = sizeof caps;
        EXPECT(api->device_caps(inst, dev, &caps), RHIFT_OK);
        EXPECT_TRUE(caps.max_texture_2d >= RHIFT_T0_MIN_TEXTURE_2D && caps.max_push_bytes >= 128 && caps.max_color_attachments >= RHIFT_T0_MIN_COLOR_ATTACHMENTS);
        EXPECT_TRUE(caps.uniform_offset_align >= 1 && caps.uniform_offset_align <= 256 &&
                    (caps.uniform_offset_align & (caps.uniform_offset_align - 1)) == 0);
        EXPECT_TRUE(caps.copy_row_pitch_align >= 1 && (caps.copy_row_pitch_align & (caps.copy_row_pitch_align - 1)) == 0);
        EXPECT_TRUE(caps.copy_offset_align >= 1 && (caps.copy_offset_align & (caps.copy_offset_align - 1)) == 0);
        EXPECT_TRUE(caps.storage_offset_align >= 4 && caps.storage_offset_align <= 256 &&
                    (caps.storage_offset_align & (caps.storage_offset_align - 1)) == 0);
        /* 2.4a tail. */
        const uint32_t known = RHIFT_CAPS_FLAG_WIREFRAME | RHIFT_CAPS_FLAG_INDEPENDENT_BLEND | RHIFT_CAPS_FLAG_POINT_LIST |
                               RHIFT_CAPS_FLAG_READBACK_CACHED | RHIFT_CAPS_FLAG_ENHANCED_BARRIERS;
        EXPECT_TRUE((caps.flags & ~known) == 0);
        /* H0b: enhanced only on D3D12 without LEGACY_BARRIERS (else 0); which one = report_barrier_model's line. */
        EXPECT_TRUE(!(caps.flags & RHIFT_CAPS_FLAG_ENHANCED_BARRIERS) ||
                    (backend == RHIFT_BACKEND_D3D12 && !(dd.flags & RHIFT_DEVICE_FLAG_LEGACY_BARRIERS)));
        if (round == 0) report_barrier_model(api, inst, dev, backend);
        if (backend == RHIFT_BACKEND_D3D12) {
            const uint32_t core = RHIFT_CAPS_FLAG_WIREFRAME | RHIFT_CAPS_FLAG_INDEPENDENT_BLEND | RHIFT_CAPS_FLAG_POINT_LIST;
            EXPECT_TRUE((caps.flags & core) == core);
            EXPECT_TRUE(caps.max_dynamic_uniform_buffers == RHIFT_MAX_DYNAMIC_OFFSETS);
            EXPECT_TRUE(caps.max_memory_allocations == 0xffffffffu);
        }
        EXPECT_TRUE(caps.max_dynamic_uniform_buffers >= 1 && caps.max_dynamic_uniform_buffers <= RHIFT_MAX_DYNAMIC_OFFSETS);
        EXPECT_TRUE(caps.max_memory_allocations >= 4096); /* Vulkan spec floor */
        EXPECT_TRUE(caps.descriptor_capacity == RHIFT_DEFAULT_DESCRIPTOR_CAPACITY &&
                    caps.sampler_capacity == RHIFT_DEFAULT_SAMPLER_CAPACITY); /* defaults asked, granted */
        EXPECT_TRUE(caps.max_pool_lists == 1024 && caps.max_list_objects == 65536); /* 2.4c bounds */
        EXPECT_TRUE(caps.reserved0 == 0);
        if (round == 0)
            printf("  caps: flags 0x%x, dyn UB %u, allocations %u, descriptors %u, samplers %u, pool lists %u, list objects %u\n",
                   caps.flags, caps.max_dynamic_uniform_buffers, caps.max_memory_allocations, caps.descriptor_capacity,
                   caps.sampler_capacity, caps.max_pool_lists, caps.max_list_objects);
        EXPECT(api->device_destroy(inst, dev), RHIFT_OK);
        printf("  device round %d: create %.1f ms\n", round, t1 - t0);
        if (live_check) {
            EXPECT_TRUE(g_log.live_lines == live_before + 1);
            EXPECT_TRUE(strstr(g_log.live, ": 0 leaked (") != NULL);
        }
        EXPECT(api->device_caps(inst, dev, &caps), RHIFT_STALE_HANDLE);
    }
}

/* Two RhiftDevices on one adapter. D3D12 (shared): both hold the one ID3D12Device D3D12 hands back; the first destroy
   must not run the live-object check (the other device and its queue are alive: that was a false leak report), the
   last one does. Vulkan: a VkDevice each, so every destroy logs its own clean check (live: always). b asks a larger
   descriptor budget (H0-26): D3D12 grants a's (shared heap pair) + one WARNING; Vulkan grants b its own. */
static void test_two_devices(RhiftInstance inst, uint32_t adapter, int live, int shared)
{
    RhiftDeviceDesc dd = device_desc(adapter);
    RhiftDevice a = { 0 }, b = { 0 };
    RhiftQueue qa, qb;
    uint64_t serial = 0;
    RhiftSubmitDesc sd;
    memset(&sd, 0, sizeof sd);
    sd.size = sizeof sd;
    int errors0, warnings0, errors1, warnings1;
    int live_before = g_log.live_lines;
    gpu_log_counts(&errors0, &warnings0);
    EXPECT(api->device_create(inst, &dd, &a), RHIFT_OK);
    dd.descriptor_capacity = 2 * RHIFT_DEFAULT_DESCRIPTOR_CAPACITY;
    EXPECT(api->device_create(inst, &dd, &b), RHIFT_OK);
    EXPECT_TRUE(a.v != 0 && b.v != 0 && a.v != b.v);
    RhiftDeviceCaps cb;
    memset(&cb, 0, sizeof cb);
    cb.size = sizeof cb;
    EXPECT(api->device_caps(inst, b, &cb), RHIFT_OK);
    gpu_log_counts(&errors1, &warnings1);
    EXPECT_TRUE(cb.descriptor_capacity == (shared ? RHIFT_DEFAULT_DESCRIPTOR_CAPACITY : 2 * RHIFT_DEFAULT_DESCRIPTOR_CAPACITY));
    EXPECT_TRUE(cb.sampler_capacity == RHIFT_DEFAULT_SAMPLER_CAPACITY);
    EXPECT_TRUE(warnings1 == warnings0 + (shared ? 1 : 0));
    if (shared) { /* once per heap pair: a third device asking more stays silent */
        RhiftDevice c = { 0 };
        EXPECT(api->device_create(inst, &dd, &c), RHIFT_OK);
        EXPECT(api->device_destroy(inst, c), RHIFT_OK);
        gpu_log_counts(&errors1, &warnings1);
        EXPECT_TRUE(warnings1 == warnings0 + 1);
    }
    EXPECT(api->device_queue(inst, a, RHIFT_QUEUE_GRAPHICS, 0, &qa), RHIFT_OK);
    EXPECT(api->device_queue(inst, b, RHIFT_QUEUE_GRAPHICS, 0, &qb), RHIFT_OK);
    EXPECT(api->queue_submit(inst, qb, &sd, &serial), RHIFT_OK);
    EXPECT(api->queue_wait(inst, b, qb, serial, RHIFT_TIMEOUT_INFINITE), RHIFT_OK);
    EXPECT(api->device_destroy(inst, a), RHIFT_OK);
    gpu_log_counts(&errors1, &warnings1);
    EXPECT_TRUE(errors1 == errors0);                    /* no false leak report */
    if (shared) EXPECT_TRUE(g_log.live_lines == live_before); /* no live check yet: b still holds the native device */
    else if (live) EXPECT_TRUE(g_log.live_lines == live_before + 1 && strstr(g_log.live, ": 0 leaked (") != NULL);
    EXPECT(api->queue_submit(inst, qb, &sd, &serial), RHIFT_OK); /* b unaffected */
    EXPECT(api->queue_wait(inst, b, qb, serial, RHIFT_TIMEOUT_INFINITE), RHIFT_OK);
    EXPECT(api->device_destroy(inst, b), RHIFT_OK);
    gpu_log_counts(&errors1, &warnings1);
    EXPECT_TRUE(errors1 == errors0);
    if (live) {
        EXPECT_TRUE(g_log.live_lines == live_before + (shared ? 1 : 2));
        EXPECT_TRUE(strstr(g_log.live, ": 0 leaked (") != NULL);
    }
}

/* H0b: a device asking the other barrier model than a live device of the same instance + adapter. D3D12 shares the
   native device (first opener's model): refused (UNSUPPORTED + one WARNING) when the models differ, else shared; once
   the first device is gone the other model opens. Vulkan: flag no effect, always OK.
   Check counts equal on every branch. */
static void test_barrier_models(RhiftInstance inst, uint32_t adapter, uint32_t backend)
{
    RhiftDeviceDesc da = device_desc(adapter);
    da.flags &= ~RHIFT_DEVICE_FLAG_LEGACY_BARRIERS; /* first opener: default (auto) model */
    RhiftDeviceDesc db = da;
    db.flags |= RHIFT_DEVICE_FLAG_LEGACY_BARRIERS;
    RhiftDevice a = { 0 }, b = { 0 };
    int errors0, warnings0, errors1, warnings1;
    gpu_log_counts(&errors0, &warnings0);
    EXPECT(api->device_create(inst, &da, &a), RHIFT_OK);
    RhiftDeviceCaps caps;
    memset(&caps, 0, sizeof caps);
    caps.size = sizeof caps;
    EXPECT(api->device_caps(inst, a, &caps), RHIFT_OK);
    int enhanced = (caps.flags & RHIFT_CAPS_FLAG_ENHANCED_BARRIERS) != 0;
    int clash = backend == RHIFT_BACKEND_D3D12 && enhanced;
    RhiftStatus s = api->device_create(inst, &db, &b);
    gpu_log_counts(&errors1, &warnings1);
    EXPECT(s, clash ? RHIFT_UNSUPPORTED : RHIFT_OK);
    EXPECT_TRUE(clash ? b.v == 0 && warnings1 == warnings0 + 1 : b.v != 0 && warnings1 == warnings0);
    if (b.v) EXPECT(api->device_destroy(inst, b), RHIFT_OK);
    else EXPECT_TRUE(1);
    EXPECT(api->device_destroy(inst, a), RHIFT_OK);
    /* `a` gone: the native device closes, so a LEGACY device opens fresh and reports legacy. */
    RhiftDevice c = { 0 };
    EXPECT(api->device_create(inst, &db, &c), RHIFT_OK);
    memset(&caps, 0, sizeof caps);
    caps.size = sizeof caps;
    EXPECT(api->device_caps(inst, c, &caps), RHIFT_OK);
    EXPECT_TRUE((caps.flags & RHIFT_CAPS_FLAG_ENHANCED_BARRIERS) == 0);
    EXPECT(api->device_destroy(inst, c), RHIFT_OK);
    gpu_log_counts(&errors1, &warnings1);
    EXPECT_TRUE(errors1 == errors0);
    printf("  barrier models: first device %s, LEGACY on the same adapter %s\n", enhanced ? "enhanced" : "legacy",
           clash ? "refused (UNSUPPORTED)" : "shared");
}

/* Submit an empty batch on (dev, q) and wait for it: the native device still works. */
static void submit_wait(RhiftInstance inst, RhiftDevice dev, RhiftQueue q)
{
    RhiftSubmitDesc sd;
    memset(&sd, 0, sizeof sd);
    sd.size = sizeof sd;
    uint64_t serial = 0;
    EXPECT(api->queue_submit(inst, q, &sd, &serial), RHIFT_OK);
    EXPECT(api->queue_wait(inst, dev, q, serial, RHIFT_TIMEOUT_INFINITE), RHIFT_OK);
}

/* H.1 B1 (D3D12): enabling the debug layer removes every live D3D12 device, so a DEBUG instance while another
   instance's device is alive is refused (UNSUPPORTED + one WARNING) and that device keeps working; once it is gone the
   DEBUG instance opens. Old code: OK, and the device was removed. Run twice (H.2 close): first in the process with
   DEBUG alone (the layer not on yet; a plain device does not pin d3d12.dll, so later tests still start unloaded), and
   after test_debug_after_last_instance with DEBUG | GPU_VALIDATION (the layer is on there and reused, GBV is not). */
static void test_debug_after_device(uint32_t backend, int hw, uint32_t flags)
{
    RhiftInstanceDesc d = instance_desc(backend, 0);
    RhiftInstance plain = NULL;
    EXPECT(api->instance_create(&d, &plain), RHIFT_OK);
    if (!plain) return;
    uint32_t adapter = pick_adapter(api, plain, hw);
    RhiftDeviceDesc dd = device_desc(adapter);
    RhiftDevice dev = { 0 };
    RhiftQueue q;
    EXPECT(api->device_create(plain, &dd, &dev), RHIFT_OK);
    EXPECT(api->device_queue(plain, dev, RHIFT_QUEUE_GRAPHICS, 0, &q), RHIFT_OK);
    submit_wait(plain, dev, q);
    int errors0, warnings0, errors1, warnings1;
    gpu_log_counts(&errors0, &warnings0);
    d = instance_desc(backend, flags);
    RhiftInstance dbg = NULL;
    RhiftStatus s = api->instance_create(&d, &dbg);
    gpu_log_counts(&errors1, &warnings1);
    EXPECT(s, RHIFT_UNSUPPORTED);
    EXPECT_TRUE(dbg == NULL && warnings1 == warnings0 + 1 && errors1 == errors0);
    if (dbg) api->instance_destroy(dbg);
    submit_wait(plain, dev, q); /* not removed */
    EXPECT(api->device_destroy(plain, dev), RHIFT_OK);
    EXPECT(api->instance_destroy(plain), RHIFT_OK);
    printf("  %s instance while a device is alive: %s\n",
           flags & RHIFT_INSTANCE_FLAG_GPU_VALIDATION ? "GPU_VALIDATION" : "DEBUG",
           s == RHIFT_UNSUPPORTED ? "refused (UNSUPPORTED)" : "accepted");
}

/* H.1 B6 (D3D12 DEBUG): two DEBUG instances share the adapter's one ID3D12Device. The first device_destroy must not
   run the live-object check (the other instance's queue would read as leaks: old code logged ERRORs); the last one
   does, clean. */
static void test_two_instances(RhiftInstance inst, uint32_t adapter, uint32_t backend)
{
    RhiftInstanceDesc d = instance_desc(backend, RHIFT_INSTANCE_FLAG_DEBUG);
    RhiftInstance other = NULL;
    EXPECT(api->instance_create(&d, &other), RHIFT_OK); /* debug layer already on: reused, no removal */
    if (!other) return;
    RhiftDeviceDesc dd = device_desc(adapter);
    RhiftDevice a = { 0 }, b = { 0 };
    RhiftQueue qa, qb;
    int errors0, warnings0, errors1, warnings1;
    int live_before = g_log.live_lines;
    gpu_log_counts(&errors0, &warnings0);
    EXPECT(api->device_create(inst, &dd, &a), RHIFT_OK);
    EXPECT(api->device_create(other, &dd, &b), RHIFT_OK);
    EXPECT(api->device_queue(inst, a, RHIFT_QUEUE_GRAPHICS, 0, &qa), RHIFT_OK);
    EXPECT(api->device_queue(other, b, RHIFT_QUEUE_GRAPHICS, 0, &qb), RHIFT_OK);
    submit_wait(inst, a, qa);
    submit_wait(other, b, qb);
    EXPECT(api->device_destroy(inst, a), RHIFT_OK);
    gpu_log_counts(&errors1, &warnings1);
    EXPECT_TRUE(errors1 == errors0 && g_log.live_lines == live_before); /* deferred, no false leaks */
    submit_wait(other, b, qb);
    EXPECT(api->device_destroy(other, b), RHIFT_OK);
    gpu_log_counts(&errors1, &warnings1);
    EXPECT_TRUE(errors1 == errors0 && warnings1 == warnings0);
    EXPECT_TRUE(g_log.live_lines == live_before + 1 && strstr(g_log.live, ": 0 leaked (") != NULL);
    EXPECT(api->instance_destroy(other), RHIFT_OK);
}

/* H.2a OC5 (D3D12 DEBUG) stress smoke: the info-queue drain lock lives in the process-wide registry entry (one per
   ID3D12Device), not per NativeDevice. Two DEBUG instances on one adapter, one thread each, open / use / close their
   device in a loop: every open drains the shared device's stored messages (attach_debug) while the other thread may be
   draining too. Workers count statuses (EXPECT is not thread-safe); main checks after join. A smoke: interleaving is
   not forced (the old per-NativeDevice lock could only fail by a torn count / get / clear, not deterministically). */
#define DRAIN_ITERS 24
typedef struct DrainArgs {
    RhiftInstance inst;
    uint32_t adapter;
    int ok;
    int bad;
} DrainArgs;

static void drain_main(void *p)
{
    DrainArgs *a = (DrainArgs *)p;
    RhiftDeviceDesc dd = device_desc(a->adapter);
    RhiftSubmitDesc sd;
    memset(&sd, 0, sizeof sd);
    sd.size = sizeof sd;
    for (int i = 0; i < DRAIN_ITERS; i++) {
        RhiftDevice dev = { 0 };
        RhiftQueue q = { 0 };
        uint64_t serial = 0;
        int good = api->device_create(a->inst, &dd, &dev) == RHIFT_OK &&
                   api->device_queue(a->inst, dev, RHIFT_QUEUE_GRAPHICS, 0, &q) == RHIFT_OK &&
                   api->queue_submit(a->inst, q, &sd, &serial) == RHIFT_OK &&
                   api->queue_wait(a->inst, dev, q, serial, RHIFT_TIMEOUT_INFINITE) == RHIFT_OK;
        if (dev.v && api->device_destroy(a->inst, dev) != RHIFT_OK) good = 0;
        if (good) a->ok++; else a->bad++;
    }
}

static void test_drain_stress(RhiftInstance inst, uint32_t adapter, uint32_t backend)
{
    RhiftInstanceDesc d = instance_desc(backend, RHIFT_INSTANCE_FLAG_DEBUG);
    RhiftInstance other = NULL;
    EXPECT(api->instance_create(&d, &other), RHIFT_OK); /* debug layer already on: reused (B1 rule admits it) */
    if (!other) return;
    int errors0, warnings0, errors1, warnings1;
    gpu_log_counts(&errors0, &warnings0);
    DrainArgs args[2] = { { inst, adapter, 0, 0 }, { other, adapter, 0, 0 } };
    GpuThread th[2];
    memset(th, 0, sizeof th);
    double t0 = now_ms();
    for (int i = 0; i < 2; i++) EXPECT_TRUE(gpu_thread_start(&th[i], drain_main, &args[i]));
    for (int i = 0; i < 2; i++) EXPECT_TRUE(gpu_thread_join(&th[i], 120000));
    gpu_log_counts(&errors1, &warnings1);
    for (int i = 0; i < 2; i++) EXPECT_TRUE(args[i].ok == DRAIN_ITERS && args[i].bad == 0);
    EXPECT_TRUE(errors1 == errors0 && warnings1 == warnings0);
    EXPECT(api->instance_destroy(other), RHIFT_OK);
    printf("  drain-lock stress (2 DEBUG instances, 1 adapter): %d + %d device cycles in %.1f ms\n", args[0].ok,
           args[1].ok, now_ms() - t0);
}

/* H0e debug toggles on a fresh instance each (after the main instance is gone; D3D12 DRED stays on process-wide
   afterwards, harmless here). GPU_VALIDATION is not toggled here (D3D12 GBV is process-global and slow): the gate runs
   a whole test under it (RHIFT_TEST_INSTANCE_FLAGS). Check counts are the same on every branch. */
/* H.1 C10: prove the SYNC_VALIDATION setting reaches the layer (a misspelt setting name is silently ignored while the
   INFO line still says on). Two copies into one buffer with no barrier between them = one WRITE_AFTER_WRITE hazard:
   exactly one validation ERROR at record time, then taken back off the error count. */
static void seeded_sync_hazard(RhiftInstance inst, int hw)
{
    uint32_t adapter = pick_adapter(api, inst, hw);
    EXPECT_TRUE(adapter != UINT32_MAX);
    if (adapter == UINT32_MAX) return;
    RhiftDeviceDesc dd = device_desc(adapter);
    RhiftDevice dev = { 0 };
    EXPECT(api->device_create(inst, &dd, &dev), RHIFT_OK);
    RhiftCommandPoolDesc pd = { sizeof pd, 0, RHIFT_QUEUE_GRAPHICS, 0, 0 };
    RhiftCommandPool pool = { 0 };
    EXPECT(api->command_pool_create(inst, dev, &pd, &pool), RHIFT_OK);
    RhiftBufferDesc sd = { sizeof sd, RHIFT_BUFFER_USAGE_COPY_SRC, 256, RHIFT_MEMORY_UPLOAD, 0 };
    RhiftBufferDesc ddsc = { sizeof ddsc, RHIFT_BUFFER_USAGE_COPY_DST, 256, RHIFT_MEMORY_DEVICE, 0 };
    RhiftBuffer src = { 0 }, dst = { 0 };
    EXPECT(api->buffer_create(inst, dev, &sd, &src), RHIFT_OK);
    EXPECT(api->buffer_create(inst, dev, &ddsc, &dst), RHIFT_OK);
    RhiftCommandListDesc cd = { sizeof cd, 0 };
    RhiftCommandList list = { 0 };
    EXPECT(api->command_list_begin(inst, pool, &cd, &list), RHIFT_OK);
    int before = g_log.errors;
    EXPECT(api->cmd_copy_buffer(inst, list, src, 0, dst, 0, 256), RHIFT_OK);
    EXPECT(api->cmd_copy_buffer(inst, list, src, 0, dst, 0, 256), RHIFT_OK); /* no barrier: WRITE_AFTER_WRITE */
    int seeded = g_log.errors - before;
    printf("  seeded sync hazard: %d validation error(s)\n", seeded);
    EXPECT_TRUE(seeded == 1);
    g_log.errors = before; /* expected: not a test failure */
    EXPECT(api->command_list_end(inst, list), RHIFT_OK);
    EXPECT(api->device_destroy(inst, dev), RHIFT_OK); /* the list is never submitted */
}

/* A host's own reference on d3d12.dll (D3D12 on Windows only; otherwise a no-op). */
#ifdef _WIN32
typedef HMODULE HostHold;
static HostHold host_hold(uint32_t backend) { return backend == RHIFT_BACKEND_D3D12 ? LoadLibraryW(L"d3d12.dll") : NULL; }
static void host_release(HostHold h) { if (h) FreeLibrary(h); }
#else
typedef void *HostHold;
static HostHold host_hold(uint32_t backend) { (void)backend; return NULL; }
static void host_release(HostHold h) { (void)h; }
#endif

/* H.2 close (D3D12, before any debug device): a DEBUG instance that made no device, destroyed; then one created while
   the host holds d3d12.dll, destroyed, and the host frees it; then a new DEBUG instance. The debug layer goes with each
   unload, so the last must switch it on again: its device has an InfoQueue and logs one clean live-object check. Old
   code kept "already on" and opened a non-debug device (WARNING "no ID3D12InfoQueue", no live check: the queue alloc
   sweep's leak oracle was blind there); e600a8a did after the host-held stage (reset only at the last close, when the
   DLL was still mapped). Ends with a debug device: d3d12.dll stays loaded after it. Vulkan: the same check. */
static void test_debug_after_last_instance(uint32_t backend, int hw)
{
    RhiftInstanceDesc d = instance_desc(backend, RHIFT_INSTANCE_FLAG_DEBUG);
    RhiftInstance inst = NULL;
    RhiftStatus s = api->instance_create(&d, &inst);
    int debug = s == RHIFT_OK;
    if (inst) EXPECT(api->instance_destroy(inst), RHIFT_OK);
    else EXPECT(s, RHIFT_UNSUPPORTED); /* no debug layer installed */
    if (!debug) d = instance_desc(backend, 0);
    HostHold hold = host_hold(backend);
    inst = NULL;
    EXPECT(api->instance_create(&d, &inst), RHIFT_OK);
    if (inst) EXPECT(api->instance_destroy(inst), RHIFT_OK);
    host_release(hold);
    inst = NULL;
    EXPECT(api->instance_create(&d, &inst), RHIFT_OK);
    if (!inst) return;
    int errors0, warnings0, errors1, warnings1;
    int live_before = g_log.live_lines;
    gpu_log_counts(&errors0, &warnings0);
    RhiftDeviceDesc dd = device_desc(pick_adapter(api, inst, hw));
    RhiftDevice dev = { 0 };
    EXPECT(api->device_create(inst, &dd, &dev), RHIFT_OK);
    if (dev.v) EXPECT(api->device_destroy(inst, dev), RHIFT_OK);
    gpu_log_counts(&errors1, &warnings1);
    EXPECT_TRUE(errors1 == errors0 && warnings1 == warnings0);
    if (debug || backend == RHIFT_BACKEND_VULKAN)
        EXPECT_TRUE(g_log.live_lines == live_before + 1 && strstr(g_log.live, ": 0 leaked (") != NULL);
    else EXPECT_TRUE(g_log.live_lines == live_before);
    EXPECT(api->instance_destroy(inst), RHIFT_OK);
    printf("  DEBUG instance after the last one closed: %s\n",
           g_log.live_lines == live_before + 1 ? "live-object check ran" : "no live-object check");
}

/* H.2 close review (GPU_CRASH_INFO + GPU_VALIDATION, no device, so d3d12.dll unloads in between): each tool's INFO
   line is logged again by a second instance created after the first was destroyed, so the tool was really switched on
   again (old code: flag kept "on" with the DLL gone -> no setter call, no line). With `host`, the host holds d3d12.dll
   across the first instance and frees it before the second (e600a8a: reset only at the last close, DLL still mapped
   then -> 0 lines). Vulkan: per instance, equal counts. */
static int tool_line_hits(uint32_t backend, uint32_t flags, const char *line, RhiftStatus *status)
{
    RhiftInstanceDesc d = instance_desc(backend, flags);
    RhiftInstance inst = NULL;
    gpu_log_watch(line);
    *status = api->instance_create(&d, &inst);
    int hits = gpu_log_watch(NULL);
    if (inst) api->instance_destroy(inst);
    return hits;
}

static const struct { uint32_t flags; const char *line; } k_tools[] = {
    { RHIFT_INSTANCE_FLAG_GPU_CRASH_INFO, "DRED auto-breadcrumbs + page faults on" },
    { RHIFT_INSTANCE_FLAG_DEBUG | RHIFT_INSTANCE_FLAG_GPU_VALIDATION, "GPU-based validation on" },
};

static void test_tools_after_last_instance(uint32_t backend, int host)
{
    for (int i = 0; i < 2; i++) {
        RhiftStatus s0, s1;
        HostHold hold = host ? host_hold(backend) : NULL;
        int first = tool_line_hits(backend, k_tools[i].flags, k_tools[i].line, &s0);
        host_release(hold);
        int second = tool_line_hits(backend, k_tools[i].flags, k_tools[i].line, &s1);
        EXPECT(s1, s0);
        EXPECT_TRUE(second == first);
        /* D3D12: DRED always there; GBV needs the debug layer (no layer -> UNSUPPORTED both times, 0 lines). */
        EXPECT_TRUE(backend != RHIFT_BACKEND_D3D12 || first == (s0 == RHIFT_OK ? 1 : 0));
        printf("  %s after the last instance closed%s: %d / %d line(s)\n", k_tools[i].line,
               host ? " (host held d3d12.dll, then freed it)" : "", first, second);
    }
}

/* H.2 close review (D3D12): while the host keeps d3d12.dll loaded the tools stay on after the last instance closes,
   so a second instance reuses them (no INFO line: no setter call; switching the debug layer on again would remove
   the host's devices). No device, so the hold is what keeps the DLL mapped (a debug device would pin it anyway).
   Red before 18d7479 (reset at every last close: the second line is logged). Vulkan: same calls, per instance. */
static void test_tools_while_host_holds(uint32_t backend)
{
    HostHold hold = host_hold(backend);
    for (int i = 0; i < 2; i++) {
        RhiftStatus s0, s1;
        int first = tool_line_hits(backend, k_tools[i].flags, k_tools[i].line, &s0);
        int second = tool_line_hits(backend, k_tools[i].flags, k_tools[i].line, &s1);
        EXPECT(s1, s0);
        EXPECT_TRUE(second <= first); /* every backend: a reused tool never logs its switch-on line again */
        EXPECT_TRUE(backend != RHIFT_BACKEND_D3D12 || (first == (s0 == RHIFT_OK ? 1 : 0) && second == 0));
        printf("  %s, host holds d3d12.dll: %d / %d line(s)\n", k_tools[i].line, first, second);
    }
    host_release(hold);
}

static void test_debug_toggles(uint32_t backend, int hw, int debug)
{
    /* SYNC_VALIDATION: Vulkan with the layer → on + its INFO line; D3D12 → UNSUPPORTED; no layer → UNSUPPORTED. */
    RhiftInstanceDesc d = instance_desc(backend, RHIFT_INSTANCE_FLAG_DEBUG | RHIFT_INSTANCE_FLAG_SYNC_VALIDATION);
    RhiftInstance inst = NULL;
    gpu_log_watch("synchronization validation on");
    RhiftStatus s = api->instance_create(&d, &inst);
    int hits = gpu_log_watch(NULL);
    int want_ok = backend == RHIFT_BACKEND_VULKAN && debug;
    EXPECT(s, want_ok ? RHIFT_OK : RHIFT_UNSUPPORTED);
    EXPECT_TRUE(hits == (s == RHIFT_OK ? 1 : 0));
    EXPECT_TRUE(s == RHIFT_OK ? inst != NULL : inst == NULL);
    if (inst) seeded_sync_hazard(inst, hw);
    if (inst) EXPECT(api->instance_destroy(inst), RHIFT_OK);
    else EXPECT_TRUE(1);
    printf("  sync validation: %s\n", s == RHIFT_OK ? "on" : "unsupported");

    /* GPU_CRASH_INFO (no DEBUG needed): instance always OK; device: D3D12 DRED on, Vulkan VK_EXT_device_fault on or
       device_create UNSUPPORTED on an adapter without it. Each outcome logs its line. */
    /* H.1 B7 (D3D12): DRED applies only to devices created after it, and a plain instance's live device on the adapter
       is shared: GPU_CRASH_INFO device_create on it = UNSUPPORTED + one WARNING (old code: OK + "GPU crash info on"). */
    RhiftInstance plain = NULL;
    RhiftDevice pdev = { 0 };
    if (backend == RHIFT_BACKEND_D3D12) {
        d = instance_desc(backend, 0);
        EXPECT(api->instance_create(&d, &plain), RHIFT_OK);
        if (plain) {
            RhiftDeviceDesc pd = device_desc(pick_adapter(api, plain, hw));
            EXPECT(api->device_create(plain, &pd, &pdev), RHIFT_OK);
        }
    }
    d = instance_desc(backend, RHIFT_INSTANCE_FLAG_GPU_CRASH_INFO);
    inst = NULL;
    EXPECT(api->instance_create(&d, &inst), RHIFT_OK);
    if (!inst) return;
    uint32_t adapter = pick_adapter(api, inst, hw);
    EXPECT_TRUE(adapter != UINT32_MAX);
    RhiftDeviceDesc dd = device_desc(adapter);
    RhiftDevice dev = { 0 };
    if (pdev.v) {
        int errors0, warnings0, errors1, warnings1;
        gpu_log_counts(&errors0, &warnings0);
        gpu_log_watch("GPU crash info on (");
        s = api->device_create(inst, &dd, &dev);
        hits = gpu_log_watch(NULL);
        gpu_log_counts(&errors1, &warnings1);
        EXPECT(s, RHIFT_UNSUPPORTED);
        EXPECT_TRUE(dev.v == 0 && hits == 0 && warnings1 == warnings0 + 1 && errors1 == errors0);
        if (dev.v) api->device_destroy(inst, dev);
        dev.v = 0;
        printf("  crash info on a device created before DRED: %s\n", s == RHIFT_UNSUPPORTED ? "refused (UNSUPPORTED)" : "accepted");
    }
    if (pdev.v) EXPECT(api->device_destroy(plain, pdev), RHIFT_OK);
    if (plain) EXPECT(api->instance_destroy(plain), RHIFT_OK);
    gpu_log_watch("GPU crash info on (");
    s = api->device_create(inst, &dd, &dev);
    hits = gpu_log_watch(NULL);
    if (backend == RHIFT_BACKEND_D3D12) EXPECT(s, RHIFT_OK);
    else EXPECT_TRUE(s == RHIFT_OK || s == RHIFT_UNSUPPORTED);
    EXPECT_TRUE(hits == (s == RHIFT_OK ? 1 : 0));
    EXPECT_TRUE(s == RHIFT_OK ? dev.v != 0 : dev.v == 0);
    if (s == RHIFT_OK) EXPECT(api->device_destroy(inst, dev), RHIFT_OK);
    else EXPECT_TRUE(1);
    printf("  crash info: %s\n", s == RHIFT_OK ? "on" : "unsupported (no VK_EXT_device_fault)");
    EXPECT(api->instance_destroy(inst), RHIFT_OK);
}

int main(void)
{
    g_test = "gpu_device";
    gpu_log_init();
    setvbuf(stdout, NULL, _IONBF, 0);
    EXPECT(rhift_get_api(RHIFT_API_VERSION_1, &api), RHIFT_OK);
    if (!api) return 255;
    uint32_t backend = test_backend();
    int hw = test_wants_hw();
    /* Skipped under RHIFT_TEST_INSTANCE_FLAGS (the gate's GPU_VALIDATION run): GBV + the debug layer are on already. */
    const char *tf = getenv("RHIFT_TEST_INSTANCE_FLAGS");
    /* Before any debug device in the process (d3d12.dll still unloads between instances; a plain device does not pin
       it, a debug device does: test_debug_after_last_instance ends with one). */
    if (backend == RHIFT_BACKEND_D3D12 && (!tf || !*tf)) test_debug_after_device(backend, hw, RHIFT_INSTANCE_FLAG_DEBUG);
    test_tools_after_last_instance(backend, 0);
    test_tools_after_last_instance(backend, 1);
    test_tools_while_host_holds(backend);
    test_debug_after_last_instance(backend, hw);
    if (backend == RHIFT_BACKEND_D3D12 && (!tf || !*tf))
        test_debug_after_device(backend, hw, RHIFT_INSTANCE_FLAG_DEBUG | RHIFT_INSTANCE_FLAG_GPU_VALIDATION);

    RhiftInstanceDesc d = instance_desc(backend, RHIFT_INSTANCE_FLAG_DEBUG);
    RhiftInstance inst = NULL;
    double t0 = now_ms();
    RhiftStatus s = api->instance_create(&d, &inst);
    double t1 = now_ms();
    int debug = s == RHIFT_OK;
    if (s == RHIFT_UNSUPPORTED) {
        printf("  SKIP debug: DEBUG instance unsupported (debug layer not installed?); retry without\n");
        d = instance_desc(backend, 0);
        t0 = now_ms();
        s = api->instance_create(&d, &inst);
        t1 = now_ms();
    }
    EXPECT(s, RHIFT_OK);
    if (s != RHIFT_OK) {
        fprintf(stderr, "gpu_device: instance_create failed (%d); %d checks, %d failed\n", s, g_run, g_failed);
        return g_failed ? (g_failed > 200 ? 200 : g_failed) : 1;
    }
    printf("  instance_create %.1f ms (debug %s)\n", t1 - t0, debug ? "on" : "off");

    test_adapters(inst, backend);
    uint32_t adapter = pick_adapter(api, inst, hw);
    int ran = adapter != UINT32_MAX;
    if (ran) {
        RhiftAdapterInfo info;
        memset(&info, 0, sizeof info);
        info.size = sizeof info;
        api->adapter_info(inst, adapter, &info);
        printf("  testing adapter %u: %s\n", adapter, info.name);
        int live = debug || backend == RHIFT_BACKEND_VULKAN;
        test_device(inst, adapter, live, backend);
        test_two_devices(inst, adapter, live, backend == RHIFT_BACKEND_D3D12);
        test_barrier_models(inst, adapter, backend);
        if (backend == RHIFT_BACKEND_D3D12 && debug) test_two_instances(inst, adapter, backend);
        if (backend == RHIFT_BACKEND_D3D12 && debug) test_drain_stress(inst, adapter, backend);
    } else {
        printf("  SKIP device: no %s adapter\n", hw ? "hardware" : "software");
    }
    EXPECT(api->instance_destroy(inst), RHIFT_OK);
    if (ran) test_debug_toggles(backend, hw, debug);

    int errors, warnings;
    gpu_log_counts(&errors, &warnings);
    EXPECT_TRUE(errors == 0);
    EXPECT_TRUE(g_log.bad_lines == 0);
    printf("gpu_device: %d checks, %d failed (backend %s, adapter %s, debug %s, device %s, %d errors, %d warnings)\n",
           g_run, g_failed, backend == RHIFT_BACKEND_D3D12 ? "d3d12" : "vulkan", hw ? "hw" : "warp",
           debug ? "on" : "off", ran ? "ran" : "skipped", errors, warnings);
    if (g_log.live_lines) printf("  last live check: %s\n", g_log.live);
    return g_failed > 200 ? 200 : g_failed;
}
