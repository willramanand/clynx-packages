/* M1 step 1.5a GPU test (1.4 P + 1.5 P): committed buffers on every memory kind, persistent maps, bounded writes, 2D
   textures + views on a real backend, through rhift.h only (static lib or RHIFT_DLL). RHIFT_TEST_BACKEND = d3d12
   (default) | vulkan (VK-1.5a); default the software adapter (WARP / lavapipe, gate), RHIFT_TEST_ADAPTER=hw = first
   hardware adapter. Instance flag DEBUG (non-DEBUG fallback + SKIP line when the debug / validation layer is
   missing). Covers: each buffer usage on DEVICE, UPLOAD / READBACK map + write, write past the end,
   offset + size overflow, DEVICE map / write -> INVALID_ARG, texture size 0 / over max -> INVALID_ARG, non-2D ->
   UNSUPPORTED, every format, view format not listed -> INVALID_ARG, view cascade on texture destroy, device destroy
   with live resources; 0 errors; clean live check (Vulkan: every device_destroy, debug or not). */
#include "gpu_common.h"
#include "alloc_sweep.h"

static const RhiftApiV1 *api;

static RhiftBufferDesc buffer_desc(uint32_t usage, uint64_t bytes, uint32_t memory)
{
    RhiftBufferDesc d;
    memset(&d, 0, sizeof d);
    d.size = sizeof d;
    d.usage = usage;
    d.byte_size = bytes;
    d.memory = memory;
    return d;
}

static RhiftTextureDesc texture_desc(uint32_t format, uint32_t usage, uint32_t w, uint32_t h)
{
    RhiftTextureDesc t;
    memset(&t, 0, sizeof t);
    t.size = sizeof t;
    t.format = format;
    t.usage = usage;
    t.width = w;
    t.height = h;
    return t;
}

static RhiftTextureViewDesc view_desc(uint32_t format)
{
    RhiftTextureViewDesc v;
    memset(&v, 0, sizeof v);
    v.size = sizeof v;
    v.format = format;
    return v;
}

static void test_buffers(RhiftInstance inst, RhiftDevice dev)
{
    static const uint32_t usages[] = {
        RHIFT_BUFFER_USAGE_VERTEX, RHIFT_BUFFER_USAGE_INDEX, RHIFT_BUFFER_USAGE_UNIFORM, RHIFT_BUFFER_USAGE_STORAGE,
        RHIFT_BUFFER_USAGE_COPY_SRC, RHIFT_BUFFER_USAGE_COPY_DST,
        RHIFT_BUFFER_USAGE_VERTEX | RHIFT_BUFFER_USAGE_INDEX | RHIFT_BUFFER_USAGE_UNIFORM | RHIFT_BUFFER_USAGE_STORAGE |
            RHIFT_BUFFER_USAGE_COPY_SRC | RHIFT_BUFFER_USAGE_COPY_DST,
    };
    for (size_t i = 0; i < sizeof usages / sizeof usages[0]; i++) {
        RhiftBufferDesc bd = buffer_desc(usages[i], 4096, RHIFT_MEMORY_DEVICE);
        RhiftBuffer b = { 0 };
        uint64_t size = 0;
        void *p = (void *)1;
        EXPECT(api->buffer_create(inst, dev, &bd, &b), RHIFT_OK);
        EXPECT(api->buffer_byte_size(inst, dev, b, &size), RHIFT_OK);
        EXPECT_TRUE(size == 4096);
        EXPECT(api->buffer_map(inst, dev, b, &p), RHIFT_INVALID_ARG);
        EXPECT_TRUE(p == NULL);
        EXPECT(api->buffer_write(inst, dev, b, 0, &size, sizeof size), RHIFT_INVALID_ARG);
        EXPECT(api->buffer_destroy(inst, dev, b), RHIFT_OK);
    }

    /* UPLOAD: mapped for life, writes land in the mapping, bounds checked. */
    RhiftBufferDesc ud = buffer_desc(RHIFT_BUFFER_USAGE_VERTEX | RHIFT_BUFFER_USAGE_INDEX | RHIFT_BUFFER_USAGE_UNIFORM |
                                     RHIFT_BUFFER_USAGE_COPY_SRC, 1000, RHIFT_MEMORY_UPLOAD);
    RhiftBuffer up = { 0 };
    void *p = NULL, *p2 = NULL;
    EXPECT(api->buffer_create(inst, dev, &ud, &up), RHIFT_OK);
    EXPECT(api->buffer_map(inst, dev, up, &p), RHIFT_OK);
    EXPECT(api->buffer_map(inst, dev, up, &p2), RHIFT_OK);
    EXPECT_TRUE(p != NULL && p == p2);
    uint8_t bytes[1000];
    for (int i = 0; i < 1000; i++) bytes[i] = (uint8_t)(i * 7 + 3);
    EXPECT(api->buffer_write(inst, dev, up, 0, bytes, sizeof bytes), RHIFT_OK);
    EXPECT_TRUE(p && memcmp(p, bytes, sizeof bytes) == 0);
    EXPECT(api->buffer_write(inst, dev, up, 999, bytes, 1), RHIFT_OK);
    EXPECT_TRUE(p && ((uint8_t *)p)[999] == bytes[0]);
    EXPECT(api->buffer_write(inst, dev, up, 999, bytes, 2), RHIFT_INVALID_ARG);   /* past the end */
    EXPECT(api->buffer_write(inst, dev, up, 1001, bytes, 0), RHIFT_INVALID_ARG);
    EXPECT(api->buffer_write(inst, dev, up, 16, bytes, UINT64_MAX - 8), RHIFT_INVALID_ARG); /* offset + size wraps */
    EXPECT(api->buffer_write(inst, dev, up, UINT64_MAX, bytes, 1), RHIFT_INVALID_ARG);
    EXPECT(api->buffer_write(inst, dev, up, 0, NULL, 1), RHIFT_INVALID_ARG);
    RhiftBufferDesc bad = buffer_desc(RHIFT_BUFFER_USAGE_STORAGE, 64, RHIFT_MEMORY_UPLOAD);
    RhiftBuffer tmp = { 0 };
    EXPECT(api->buffer_create(inst, dev, &bad, &tmp), RHIFT_INVALID_ARG);

    /* READBACK: COPY_DST only, mapped, not writable by the host. */
    RhiftBufferDesc rd = buffer_desc(RHIFT_BUFFER_USAGE_COPY_DST, 256, RHIFT_MEMORY_READBACK);
    RhiftBuffer rb = { 0 };
    void *r = NULL;
    EXPECT(api->buffer_create(inst, dev, &rd, &rb), RHIFT_OK);
    EXPECT(api->buffer_map(inst, dev, rb, &r), RHIFT_OK);
    EXPECT_TRUE(r != NULL && r != p);
    volatile uint8_t sink = r ? ((volatile uint8_t *)r)[255] : 0; /* readable */
    (void)sink;
    EXPECT(api->buffer_write(inst, dev, rb, 0, bytes, 4), RHIFT_INVALID_ARG);
    rd.usage = RHIFT_BUFFER_USAGE_COPY_DST | RHIFT_BUFFER_USAGE_COPY_SRC;
    EXPECT(api->buffer_create(inst, dev, &rd, &tmp), RHIFT_INVALID_ARG);
    EXPECT_TRUE(tmp.v == 0);

    /* Big DEVICE buffer (64 MiB): real allocation, then freed. */
    RhiftBufferDesc big = buffer_desc(RHIFT_BUFFER_USAGE_STORAGE, 64ull << 20, RHIFT_MEMORY_DEVICE);
    RhiftBuffer bb = { 0 };
    EXPECT(api->buffer_create(inst, dev, &big, &bb), RHIFT_OK);
    EXPECT(api->buffer_destroy(inst, dev, bb), RHIFT_OK);
    /* H.1 C2: RHIFT_MAX_BUFFER_SIZE (2^40) passes core validation but no adapter holds it in one allocation:
       OUT_OF_MEMORY before any driver call that breaks a limit (Vulkan: maxBufferSize / maxMemoryAllocationSize /
       heap size; the validation layer reported the old allocateMemory past the heap), no ERROR line, handle zero.
       H.1 B9: D3D12 too (it once logged debug-layer errors on WARP and removed the device on an RTX 5090). */
    int errors_before = g_log.errors;
    for (uint32_t m = RHIFT_MEMORY_DEVICE; m <= RHIFT_MEMORY_READBACK; m++) {
        uint32_t usage = m == RHIFT_MEMORY_DEVICE ? RHIFT_BUFFER_USAGE_STORAGE
                       : m == RHIFT_MEMORY_UPLOAD ? RHIFT_BUFFER_USAGE_COPY_SRC : RHIFT_BUFFER_USAGE_COPY_DST;
        RhiftBufferDesc huge = buffer_desc(usage, RHIFT_MAX_BUFFER_SIZE, m);
        RhiftBuffer hb = { 0 };
        EXPECT(api->buffer_create(inst, dev, &huge, &hb), RHIFT_OUT_OF_MEMORY);
        EXPECT_TRUE(hb.v == 0);
    }
    EXPECT_TRUE(g_log.errors == errors_before);
    EXPECT(api->buffer_destroy(inst, dev, rb), RHIFT_OK);

    /* H.1 B9: below the 2^40 cases, both backends: 2^39 DEVICE (no test machine has 512 GiB) -> OUT_OF_MEMORY, 4 GiB
       UPLOAD (D3D12 CPU-visible limit; Vulkan may grant it) OK or OUT_OF_MEMORY, no driver error, device still usable. */
    int e0, e1, w;
    gpu_log_counts(&e0, &w);
    tmp.v = 0;
    RhiftBufferDesc half = buffer_desc(RHIFT_BUFFER_USAGE_STORAGE, RHIFT_MAX_BUFFER_SIZE / 2, RHIFT_MEMORY_DEVICE);
    EXPECT(api->buffer_create(inst, dev, &half, &tmp), RHIFT_OUT_OF_MEMORY);
    RhiftBufferDesc up4 = buffer_desc(RHIFT_BUFFER_USAGE_COPY_SRC, 4ull << 30, RHIFT_MEMORY_UPLOAD);
    RhiftStatus s4 = api->buffer_create(inst, dev, &up4, &tmp);
    if (s4 == RHIFT_OK) EXPECT(api->buffer_destroy(inst, dev, tmp), RHIFT_OK); /* Vulkan may grant it */
    else EXPECT(s4, RHIFT_OUT_OF_MEMORY);
    gpu_log_counts(&e1, &w);
    check_status(e1 - e0, 0, "2^39 / 4 GiB buffers: 0 new errors", __LINE__);
    EXPECT(api->buffer_create(inst, dev, &big, &bb), RHIFT_OK); /* device not removed */
    EXPECT(api->buffer_destroy(inst, dev, bb), RHIFT_OK);
    /* `up` left live: device_destroy frees it. */
}

static void test_textures(RhiftInstance inst, RhiftDevice dev)
{
    RhiftDeviceCaps caps;
    memset(&caps, 0, sizeof caps);
    caps.size = sizeof caps;
    EXPECT(api->device_caps(inst, dev, &caps), RHIFT_OK);
    RhiftTexture t = { 0 }, bad = { 0 };
    RhiftTextureDesc td = texture_desc(RHIFT_FORMAT_RGBA8_UNORM, RHIFT_TEXTURE_USAGE_SAMPLED, 0, 16);
    EXPECT(api->texture_create(inst, dev, &td, &bad), RHIFT_INVALID_ARG);
    td.width = 16; td.height = 0;
    EXPECT(api->texture_create(inst, dev, &td, &bad), RHIFT_INVALID_ARG);
    td.height = caps.max_texture_2d + 1;
    EXPECT(api->texture_create(inst, dev, &td, &bad), RHIFT_INVALID_ARG);
    td.height = 16; td.width = caps.max_texture_2d + 1;
    EXPECT(api->texture_create(inst, dev, &td, &bad), RHIFT_INVALID_ARG);
    td.width = 16;
    td.dim = RHIFT_TEXTURE_DIM_1D;
    EXPECT(api->texture_create(inst, dev, &td, &bad), RHIFT_UNSUPPORTED);
    td.dim = RHIFT_TEXTURE_DIM_3D;
    EXPECT(api->texture_create(inst, dev, &td, &bad), RHIFT_UNSUPPORTED);
    td.dim = RHIFT_TEXTURE_DIM_CUBE;
    EXPECT(api->texture_create(inst, dev, &td, &bad), RHIFT_UNSUPPORTED);
    td.dim = RHIFT_TEXTURE_DIM_2D; td.memory = RHIFT_MEMORY_READBACK;
    EXPECT(api->texture_create(inst, dev, &td, &bad), RHIFT_UNSUPPORTED);
    td.memory = RHIFT_MEMORY_DEVICE;
    EXPECT_TRUE(bad.v == 0);

    /* Every format, sampled + color attachment, one view each. */
    for (uint32_t f = RHIFT_FORMAT_RGBA8_UNORM; f <= RHIFT_FORMAT_RGBA32_FLOAT; f++) {
        RhiftTextureDesc fd = texture_desc(f, RHIFT_TEXTURE_USAGE_SAMPLED | RHIFT_TEXTURE_USAGE_COLOR_ATTACHMENT |
                                              RHIFT_TEXTURE_USAGE_COPY_SRC | RHIFT_TEXTURE_USAGE_COPY_DST, 64, 32);
        RhiftTexture ft = { 0 };
        RhiftTextureView fv = { 0 };
        RhiftTextureViewDesc vd = view_desc(0);
        EXPECT(api->texture_create(inst, dev, &fd, &ft), RHIFT_OK);
        EXPECT(api->texture_view_create(inst, dev, ft, &vd, &fv), RHIFT_OK);
        EXPECT(api->texture_view_destroy(inst, dev, fv), RHIFT_OK);
        EXPECT(api->texture_destroy(inst, dev, ft), RHIFT_OK);
    }

    /* Max-size texture (sampled only). */
    RhiftTextureDesc md = texture_desc(RHIFT_FORMAT_R8_UNORM, RHIFT_TEXTURE_USAGE_SAMPLED, caps.max_texture_2d, 4);
    EXPECT(api->texture_create(inst, dev, &md, &t), RHIFT_OK);
    EXPECT(api->texture_destroy(inst, dev, t), RHIFT_OK);

    /* Views: format rules, sampled-only / attachment-only, cascade. */
    td = texture_desc(RHIFT_FORMAT_BGRA8_UNORM, RHIFT_TEXTURE_USAGE_SAMPLED | RHIFT_TEXTURE_USAGE_COLOR_ATTACHMENT, 128, 128);
    td.view_formats[0] = RHIFT_FORMAT_BGRA8_SRGB;
    EXPECT(api->texture_create(inst, dev, &td, &t), RHIFT_OK);
    RhiftTextureView v[3] = { { 0 }, { 0 }, { 0 } }, vbad = { 0 };
    RhiftTextureViewDesc vd = view_desc(RHIFT_FORMAT_RGBA8_UNORM);
    EXPECT(api->texture_view_create(inst, dev, t, &vd, &vbad), RHIFT_INVALID_ARG);  /* not listed */
    vd.format = RHIFT_FORMAT_BGRA8_SRGB;  /* listed cast (H0-6: TYPELESS / MUTABLE_FORMAT) */
    RhiftTextureView cast = { 0 };
    EXPECT(api->texture_view_create(inst, dev, t, &vd, &cast), RHIFT_OK);
    EXPECT(api->texture_view_destroy(inst, dev, cast), RHIFT_OK);
    vd.format = 0; vd.mip_base = 1;
    EXPECT(api->texture_view_create(inst, dev, t, &vd, &vbad), RHIFT_INVALID_ARG);
    EXPECT_TRUE(vbad.v == 0);
    vd.mip_base = 0;
    for (int i = 0; i < 3; i++) EXPECT(api->texture_view_create(inst, dev, t, &vd, &v[i]), RHIFT_OK);
    EXPECT(api->texture_view_destroy(inst, dev, v[1]), RHIFT_OK);
    EXPECT(api->texture_destroy(inst, dev, t), RHIFT_OK);
    EXPECT(api->texture_view_destroy(inst, dev, v[0]), RHIFT_STALE_HANDLE);
    EXPECT(api->texture_view_destroy(inst, dev, v[2]), RHIFT_STALE_HANDLE);

    RhiftTextureDesc sd = texture_desc(RHIFT_FORMAT_RGBA16_FLOAT, RHIFT_TEXTURE_USAGE_SAMPLED, 32, 32);
    RhiftTextureDesc ad = texture_desc(RHIFT_FORMAT_RGBA8_SRGB, RHIFT_TEXTURE_USAGE_COLOR_ATTACHMENT, 32, 32);
    RhiftTextureDesc cd = texture_desc(RHIFT_FORMAT_R32_UINT, RHIFT_TEXTURE_USAGE_COPY_DST, 32, 32);
    RhiftTexture st = { 0 }, at = { 0 }, ct = { 0 };
    RhiftTextureView sv = { 0 }, av = { 0 };
    EXPECT(api->texture_create(inst, dev, &sd, &st), RHIFT_OK);
    EXPECT(api->texture_create(inst, dev, &ad, &at), RHIFT_OK);
    EXPECT(api->texture_create(inst, dev, &cd, &ct), RHIFT_OK);
    vd = view_desc(0);
    EXPECT(api->texture_view_create(inst, dev, st, &vd, &sv), RHIFT_OK);
    EXPECT(api->texture_view_create(inst, dev, at, &vd, &av), RHIFT_OK);
    EXPECT(api->texture_view_create(inst, dev, ct, &vd, &vbad), RHIFT_INVALID_ARG); /* neither SAMPLED nor ATTACHMENT */
    /* st / at / ct + sv / av left live: device_destroy frees them (views first). */
}

/* H.1 C19: 4100 samplers, past the RTX 5090's maxSamplerAllocationCount (4000): each create OK, or OUT_OF_MEMORY
   once the device limit is reached (never past it: the validation layer flagged the old 4001st vkCreateSampler);
   no ERROR line; destroying them frees the count (a new sampler is OK again). */
/* H.2e sweep: 0 = the 8-call dense form, 1 = full counts (the sparse growth sweep). */
static int g_many_full;

static void test_many_samplers(RhiftInstance inst, RhiftDevice dev)
{
    enum { N_MAX = 4100 };
    static RhiftSampler smp[N_MAX];
    const int N = g_sweeping && !g_many_full ? 8 : N_MAX; /* H.2e alloc sweep: 8 calls dense (never-abort.md) */
    RhiftSamplerDesc sd;
    memset(&sd, 0, sizeof sd);
    sd.size = sizeof sd;
    int errors_before = g_log.errors;
    int made = 0, oom = 0, other = 0;
    for (int i = 0; i < N; i++) {
        memset(&smp[i], 0, sizeof smp[i]);
        RhiftStatus s = api->sampler_create(inst, dev, &sd, &smp[i]);
        if (g_sweeping && !(s == RHIFT_OUT_OF_MEMORY && i >= 4000)) EXPECT(s, RHIFT_OK); /* past 4000: device limit */
        if (s == RHIFT_OK) made += oom == 0;  /* OK after an OOM would be counted as other */
        else if (s == RHIFT_OUT_OF_MEMORY) oom++;
        else other++;
        if (s == RHIFT_OK && oom) other++;
    }
    printf("  %d samplers made, %d OUT_OF_MEMORY\n", made, oom);
    EXPECT_TRUE(other == 0);
    EXPECT_TRUE(made + oom == N);
    if (!g_sweeping) EXPECT_TRUE(made >= 4000); /* every T0 adapter here (5090 4000, lavapipe / WARP more) */
    EXPECT_TRUE(g_log.errors == errors_before);
    int bad_destroy = 0;
    for (int i = 0; i < N; i++) bad_destroy += smp[i].v && api->sampler_destroy(inst, dev, smp[i]) != RHIFT_OK;
    EXPECT_TRUE(bad_destroy == 0);
    RhiftSampler again = { 0 };
    EXPECT(api->sampler_create(inst, dev, &sd, &again), RHIFT_OK);
    EXPECT(api->sampler_destroy(inst, dev, again), RHIFT_OK);
}

/* live: device_destroy logs a live-object check (D3D12: DEBUG only; Vulkan: always). shared: two devices on one
   adapter share one native device (D3D12, checked at the last destroy); Vulkan opens a VkDevice per RhiftDevice, so
   each destroy logs its own check. */
/* 5000 views (each an SRV + an RTV on D3D12) on one texture: past one CPU heap of either kind (RTV 1024 / SRV 4096 per
   heap, H0f: the chain grows); destroy a batch + re-create it (free slots reused); destroy all. One check per phase. */
static void test_many_views(RhiftInstance inst, RhiftDevice dev)
{
    enum { N_MAX = 5000 };
    static RhiftTextureView v[N_MAX];
    const int small = g_sweeping && !g_many_full; /* H.2e sweep: 8 views dense (never-abort.md) */
    const int N = small ? 8 : N_MAX, BATCH = small ? 3 : 1500;
    RhiftTextureDesc td = texture_desc(RHIFT_FORMAT_RGBA8_UNORM,
                                       RHIFT_TEXTURE_USAGE_SAMPLED | RHIFT_TEXTURE_USAGE_COLOR_ATTACHMENT, 8, 8);
    RhiftTexture t = { 0 };
    EXPECT(api->texture_create(inst, dev, &td, &t), RHIFT_OK);
    RhiftTextureViewDesc vd = view_desc(0);
    double t0 = now_ms();
    int made = 0;
    RhiftStatus first_bad = RHIFT_OK;
    for (int i = 0; i < N; i++) {
        memset(&v[i], 0, sizeof v[i]);
        RhiftStatus s = api->texture_view_create(inst, dev, t, &vd, &v[i]);
        if (g_sweeping) EXPECT(s, RHIFT_OK);
        if (s == RHIFT_OK) made++;
        else if (first_bad == RHIFT_OK) first_bad = s;
    }
    if (made != N) printf("  many views: %d of %d made, first failure %d\n", made, N, first_bad);
    EXPECT_TRUE(made == N);
    int freed = 0, remade = 0;
    for (int i = 0; i < BATCH; i++) freed += api->texture_view_destroy(inst, dev, v[i * 3]) == RHIFT_OK;
    EXPECT_TRUE(freed == BATCH);
    for (int i = 0; i < BATCH; i++) {
        RhiftStatus s = api->texture_view_create(inst, dev, t, &vd, &v[i * 3]);
        if (g_sweeping) EXPECT(s, RHIFT_OK);
        remade += s == RHIFT_OK;
    }
    EXPECT_TRUE(remade == BATCH);
    freed = 0;
    for (int i = 0; i < N; i++) freed += v[i].v && api->texture_view_destroy(inst, dev, v[i]) == RHIFT_OK;
    EXPECT_TRUE(freed == made);
    printf("  %d views create + %d recreate + destroy: %.1f ms\n", N, BATCH, now_ms() - t0);
    EXPECT(api->texture_destroy(inst, dev, t), RHIFT_OK);
}

/* H.2e sparse growth sweep bodies: the full counts (descriptor heap chains grow: RTV 1024 / SRV 4096 per heap). */
static void sweep_views_growth(RhiftInstance inst, RhiftDevice dev)
{
    g_many_full = 1;
    test_many_views(inst, dev);
    g_many_full = 0;
}
static void sweep_samplers_growth(RhiftInstance inst, RhiftDevice dev)
{
    g_many_full = 1;
    test_many_samplers(inst, dev);
    g_many_full = 0;
}

static void test_device(RhiftInstance inst, uint32_t adapter, int live, int shared)
{
    RhiftDeviceDesc dd = device_desc(adapter);
    RhiftDevice dev = { 0 };
    int live_before = g_log.live_lines;
    EXPECT(api->device_create(inst, &dd, &dev), RHIFT_OK);
    double t0 = now_ms();
    test_buffers(inst, dev);
    test_textures(inst, dev);
    test_many_views(inst, dev);
    test_many_samplers(inst, dev);
    printf("  resource suite on one device: %.1f ms\n", now_ms() - t0);
    EXPECT(api->device_destroy(inst, dev), RHIFT_OK);
    if (live) {
        EXPECT_TRUE(g_log.live_lines == live_before + 1);
        EXPECT_TRUE(strstr(g_log.live, ": 0 leaked (") != NULL);
    }
    EXPECT(api->device_destroy(inst, dev), RHIFT_STALE_HANDLE);

    /* Two devices on one adapter (D3D12: one shared native device): resources on both, destroyed in either order. */
    RhiftDevice a = { 0 }, b = { 0 };
    EXPECT(api->device_create(inst, &dd, &a), RHIFT_OK);
    EXPECT(api->device_create(inst, &dd, &b), RHIFT_OK);
    RhiftTextureDesc td = texture_desc(RHIFT_FORMAT_RGBA8_UNORM, RHIFT_TEXTURE_USAGE_SAMPLED, 8, 8);
    RhiftTexture ta = { 0 }, tb = { 0 };
    RhiftTextureView va = { 0 }, vb = { 0 };
    RhiftTextureViewDesc vd = view_desc(0);
    EXPECT(api->texture_create(inst, a, &td, &ta), RHIFT_OK);
    EXPECT(api->texture_create(inst, b, &td, &tb), RHIFT_OK);
    EXPECT(api->texture_view_create(inst, a, ta, &vd, &va), RHIFT_OK);
    EXPECT(api->texture_view_create(inst, b, tb, &vd, &vb), RHIFT_OK);
    EXPECT(api->texture_view_create(inst, a, tb, &vd, &va), RHIFT_WRONG_DEVICE);
    EXPECT(api->device_destroy(inst, a), RHIFT_OK);
    if (live) {
        EXPECT_TRUE(g_log.live_lines == live_before + (shared ? 1 : 2));
        if (!shared) EXPECT_TRUE(strstr(g_log.live, ": 0 leaked (") != NULL);
    }
    EXPECT(api->texture_view_destroy(inst, b, vb), RHIFT_OK);
    EXPECT(api->device_destroy(inst, b), RHIFT_OK);
    if (live) {
        EXPECT_TRUE(g_log.live_lines == live_before + (shared ? 2 : 3));
        EXPECT_TRUE(strstr(g_log.live, ": 0 leaked (") != NULL);
    }
}

int main(void)
{
    g_test = "gpu_resource";
    gpu_log_init();
    setvbuf(stdout, NULL, _IONBF, 0);
    EXPECT(rhift_get_api(RHIFT_API_VERSION_1, &api), RHIFT_OK);
    if (!api) return 255;
    uint32_t backend = test_backend();
    int hw = test_wants_hw();

    RhiftInstanceDesc d = instance_desc(backend, RHIFT_INSTANCE_FLAG_DEBUG);
    d.max_objects = 16384; /* test_many_views: 5000 views + a few objects, past the 4096 default */
    RhiftInstance inst = NULL;
    RhiftStatus s = api->instance_create(&d, &inst);
    int debug = s == RHIFT_OK;
    if (s == RHIFT_UNSUPPORTED) {
        printf("  SKIP debug: DEBUG instance unsupported (debug layer not installed?); retry without\n");
        d = instance_desc(backend, 0);
        d.max_objects = 16384;
        s = api->instance_create(&d, &inst);
    }
    EXPECT(s, RHIFT_OK);
    if (s == RHIFT_OK && sweep_env_on("RHIFT_TEST_ALLOC_SWEEP")) {
        /* H.2e: every body. many_views / many_samplers: dense with 8 creates, then sparse at full count (heap growth;
           one run per allocation shape). Sweep instances get max_objects 16384 like the main one (5000 views). */
        EXPECT(api->instance_destroy(inst), RHIFT_OK);
        static const char *const names[] = { "buffers", "textures", "many_views", "many_samplers", "views_growth",
                                             "samplers_growth" };
        static const SweepBody bodies[] = { test_buffers, test_textures, test_many_views, test_many_samplers,
                                            sweep_views_growth, sweep_samplers_growth };
        g_sweep_sparse = (1u << 4) | (1u << 5);
        g_sweep_max_objects = 16384;
        int f = sweep_all(api, backend, debug ? RHIFT_INSTANCE_FLAG_DEBUG : 0, hw, names, bodies, 6);
        return g_failed ? (g_failed > 200 ? 200 : g_failed) : f;
    }
    if (s != RHIFT_OK) {
        fprintf(stderr, "gpu_resource: instance_create failed (%d); %d checks, %d failed\n", s, g_run, g_failed);
        return g_failed ? (g_failed > 200 ? 200 : g_failed) : 1;
    }

    uint32_t adapter = pick_adapter(api, inst, hw);
    if (adapter == UINT32_MAX) printf("  SKIP resource: no %s adapter\n", hw ? "hardware" : "software");
    int ran = adapter != UINT32_MAX;
    if (ran) {
        RhiftAdapterInfo info;
        memset(&info, 0, sizeof info);
        info.size = sizeof info;
        api->adapter_info(inst, adapter, &info);
        printf("  testing adapter %u: %s\n", adapter, info.name);
        test_device(inst, adapter, debug || backend == RHIFT_BACKEND_VULKAN, backend == RHIFT_BACKEND_D3D12);
    }
    EXPECT(api->instance_destroy(inst), RHIFT_OK);

    int errors, warnings;
    gpu_log_counts(&errors, &warnings);
    EXPECT_TRUE(errors == 0);
    EXPECT_TRUE(g_log.bad_lines == 0);
    printf("gpu_resource: %d checks, %d failed (backend %s, adapter %s, debug %s, device %s, %d errors, %d warnings)\n",
           g_run, g_failed, backend == RHIFT_BACKEND_D3D12 ? "d3d12" : "vulkan", hw ? "hw" : "warp",
           debug ? "on" : "off", ran ? "ran" : "skipped", errors, warnings);
    if (g_log.live_lines) printf("  last live check: %s\n", g_log.live);
    return g_failed > 200 ? 200 : g_failed;
}
