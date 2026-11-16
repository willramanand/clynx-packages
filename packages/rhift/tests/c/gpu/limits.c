/* H.2f GPU test: limits + sub-range traffic on a real backend, through rhift.h only (static lib or RHIFT_DLL).
   RHIFT_TEST_BACKEND = d3d12 (default) | vulkan; RHIFT_TEST_ADAPTER = warp (default: WARP / lavapipe) | hw.
   Covers (triage rows of docs/architecture/h2-plan.md):
     R138 buffer sub-range traffic: RhiftBarrier has no offset / size (a buffer barrier covers the whole buffer), so
          the test copies disjoint + overlapping sub-ranges in and out of one buffer, ordered by whole-buffer
          barriers (COPY_DST -> COPY_DST between writes, COPY_DST -> COPY_SRC before reads) and checks every byte.
     R150 shader-visible heap full: own instance (D3D12 sizes the heap pair per adapter per instance at the first
          device), tiny descriptor_capacity / sampler_capacity: groups fill it -> OUT_OF_MEMORY + WARNING (status, no
          crash), a freed group's slots are reused, device destroy leaks nothing. Every backend + driver refuses at
          the same group count (the shared rule rhift::group_view_slots / group_sampler_slots; Vulkan charges it
          before vkAllocateDescriptorSets).
     R157 D3D12 CPU view heaps: 1100 render-target views (> RTV_CHUNK 1024: chain growth) and 4200 sampled views
          (> SRV_CHUNK 4096); the last RTV clears + reads back exactly; all freed, made again (slot reuse).
     R145 command pools: max_lists 2 -> a third list (recording or in flight) is OUT_OF_MEMORY until a submitted one
          completed; max_lists = caps max_pool_lists recording at once, one more OUT_OF_MEMORY. Lists referencing
          1024 and 65536 distinct objects (bind groups + one pipeline): one more distinct object -> OUT_OF_MEMORY,
          an unrelated destroy forces the submit's stale scan, submit + wait OK (timed: the dedupe is O(n^2)).
   0 errors; clean live check (D3D12: DEBUG only; Vulkan: every device_destroy). */
#include "gpu_common.h"
#include "gpu_blob.h"

static const RhiftApiV1 *api;
static uint32_t g_backend;
static int g_debug;

static RhiftShaderBlob shader(const Blob *b, uint32_t index)
{
    RhiftShaderBlob s;
    s.bytes = b->bytes;
    s.byte_size = b->size;
    s.entry = gpu_shaders_blobs[index].entry;
    return s;
}

static RhiftBarrier barrier(uint32_t kind, uint64_t handle, uint32_t before, uint32_t after)
{
    RhiftBarrier b;
    memset(&b, 0, sizeof b);
    b.kind = kind;
    b.handle = handle;
    b.access_before = before;
    b.access_after = after;
    return b;
}

typedef struct Dev {
    RhiftInstance inst;
    RhiftDevice dev;
    RhiftQueue q;
    RhiftCommandPool pool;
    int live_before;
} Dev;

static int dev_open(Dev *d, RhiftInstance inst, uint32_t adapter, uint32_t descriptors, uint32_t samplers)
{
    memset(d, 0, sizeof *d);
    d->inst = inst;
    RhiftDeviceDesc dd = device_desc(adapter);
    dd.descriptor_capacity = descriptors;
    dd.sampler_capacity = samplers;
    d->live_before = g_log.live_lines;
    RhiftStatus s = api->device_create(inst, &dd, &d->dev);
    EXPECT(s, RHIFT_OK);
    if (s != RHIFT_OK) return 0;
    EXPECT(api->device_queue(inst, d->dev, RHIFT_QUEUE_GRAPHICS, 0, &d->q), RHIFT_OK);
    RhiftCommandPoolDesc pd = { sizeof pd, 0, RHIFT_QUEUE_GRAPHICS, 0, 0 };
    EXPECT(api->command_pool_create(inst, d->dev, &pd, &d->pool), RHIFT_OK);
    return 1;
}

/* Cascade destroy + live-object check (D3D12: DEBUG only; Vulkan: always). */
static void dev_close(Dev *d)
{
    EXPECT(api->device_destroy(d->inst, d->dev), RHIFT_OK);
    if (g_debug || g_backend == RHIFT_BACKEND_VULKAN) {
        EXPECT_TRUE(g_log.live_lines == d->live_before + 1);
        EXPECT_TRUE(strstr(g_log.live, ": 0 leaked (") != NULL);
    }
}

static RhiftCommandList begin(Dev *d)
{
    RhiftCommandListDesc cd = { sizeof cd, 0 };
    RhiftCommandList l = { 0 };
    EXPECT(api->command_list_begin(d->inst, d->pool, &cd, &l), RHIFT_OK);
    return l;
}

static uint64_t submit(Dev *d, RhiftCommandList l)
{
    EXPECT(api->command_list_end(d->inst, l), RHIFT_OK);
    RhiftSubmitDesc sub;
    memset(&sub, 0, sizeof sub);
    sub.size = sizeof sub;
    sub.lists = &l;
    sub.list_count = 1;
    uint64_t serial = 0;
    EXPECT(api->queue_submit(d->inst, d->q, &sub, &serial), RHIFT_OK);
    return serial;
}

static void submit_wait(Dev *d, RhiftCommandList l)
{
    uint64_t serial = submit(d, l);
    EXPECT(api->queue_wait(d->inst, d->dev, d->q, serial, RHIFT_TIMEOUT_INFINITE), RHIFT_OK);
}

static RhiftBuffer make_buffer(Dev *d, uint32_t usage, uint64_t bytes, uint32_t memory)
{
    RhiftBufferDesc bd = { sizeof bd, usage, bytes, memory, 0 };
    RhiftBuffer b = { 0 };
    EXPECT(api->buffer_create(d->inst, d->dev, &bd, &b), RHIFT_OK);
    return b;
}

/* ---- R138: sub-range copies ordered by whole-buffer barriers ---- */

#define SUB_BYTES 256u
static void test_sub_ranges(Dev *d)
{
    uint8_t src[SUB_BYTES];
    for (uint32_t i = 0; i < SUB_BYTES; i++) src[i] = (uint8_t)(i * 7u + 3u);
    RhiftBuffer up = make_buffer(d, RHIFT_BUFFER_USAGE_COPY_SRC, SUB_BYTES, RHIFT_MEMORY_UPLOAD);
    EXPECT(api->buffer_write(d->inst, d->dev, up, 0, src, SUB_BYTES), RHIFT_OK);
    RhiftBuffer mid = make_buffer(d, RHIFT_BUFFER_USAGE_COPY_SRC | RHIFT_BUFFER_USAGE_COPY_DST, SUB_BYTES,
                                  RHIFT_MEMORY_DEVICE);
    RhiftBuffer rb = make_buffer(d, RHIFT_BUFFER_USAGE_COPY_DST, SUB_BYTES, RHIFT_MEMORY_READBACK);

    RhiftCommandList l = begin(d);
    RhiftBarrier b[2];
    b[0] = barrier(RHIFT_BARRIER_KIND_BUFFER, mid.v, 0, RHIFT_ACCESS_BIT_COPY_DST);
    EXPECT(api->cmd_barrier(d->inst, l, b, 1), RHIFT_OK);
    /* mid = up[128..256) at [0, 128), then up[0..64) at [128, 192), then up[200..256) at [192, 248) */
    EXPECT(api->cmd_copy_buffer(d->inst, l, up, 128, mid, 0, 128), RHIFT_OK);
    b[0] = barrier(RHIFT_BARRIER_KIND_BUFFER, mid.v, RHIFT_ACCESS_BIT_COPY_DST, RHIFT_ACCESS_BIT_COPY_DST);
    EXPECT(api->cmd_barrier(d->inst, l, b, 1), RHIFT_OK);
    EXPECT(api->cmd_copy_buffer(d->inst, l, up, 0, mid, 128, 64), RHIFT_OK);
    EXPECT(api->cmd_barrier(d->inst, l, b, 1), RHIFT_OK);
    EXPECT(api->cmd_copy_buffer(d->inst, l, up, 200, mid, 192, 56), RHIFT_OK);
    /* overlapping rewrite of [96, 160) after a WAW barrier: up[16..80) */
    EXPECT(api->cmd_barrier(d->inst, l, b, 1), RHIFT_OK);
    EXPECT(api->cmd_copy_buffer(d->inst, l, up, 16, mid, 96, 64), RHIFT_OK);
    b[0] = barrier(RHIFT_BARRIER_KIND_BUFFER, mid.v, RHIFT_ACCESS_BIT_COPY_DST, RHIFT_ACCESS_BIT_COPY_SRC);
    b[1] = barrier(RHIFT_BARRIER_KIND_BUFFER, rb.v, 0, RHIFT_ACCESS_BIT_COPY_DST);
    EXPECT(api->cmd_barrier(d->inst, l, b, 2), RHIFT_OK);
    /* read back out of order: rb[0, 120) = mid[128, 248), rb[120, 248) = mid[0, 128) */
    EXPECT(api->cmd_copy_buffer(d->inst, l, mid, 128, rb, 0, 120), RHIFT_OK);
    EXPECT(api->cmd_copy_buffer(d->inst, l, mid, 0, rb, 120, 128), RHIFT_OK);
    b[0] = barrier(RHIFT_BARRIER_KIND_BUFFER, rb.v, RHIFT_ACCESS_BIT_COPY_DST, RHIFT_ACCESS_BIT_HOST_READ);
    EXPECT(api->cmd_barrier(d->inst, l, b, 1), RHIFT_OK);
    submit_wait(d, l);

    uint8_t want_mid[SUB_BYTES];
    memset(want_mid, 0, sizeof want_mid);
    memcpy(want_mid, src + 128, 128);
    memcpy(want_mid + 128, src, 64);
    memcpy(want_mid + 192, src + 200, 56);
    memcpy(want_mid + 96, src + 16, 64);
    uint8_t want[248];
    memcpy(want, want_mid + 128, 120);
    memcpy(want + 120, want_mid, 128);
    void *m = NULL;
    EXPECT(api->buffer_map(d->inst, d->dev, rb, &m), RHIFT_OK);
    int bad = -1;
    for (int i = 0; m && i < 248; i++)
        if (((const uint8_t *)m)[i] != want[i]) { bad = i; break; }
    EXPECT_TRUE(m && bad < 0);
    if (bad >= 0) printf("    sub-range: first wrong byte %d (got %u want %u)\n", bad, ((const uint8_t *)m)[bad], want[bad]);
    EXPECT(api->buffer_destroy(d->inst, d->dev, up), RHIFT_OK);
    EXPECT(api->buffer_destroy(d->inst, d->dev, mid), RHIFT_OK);
    EXPECT(api->buffer_destroy(d->inst, d->dev, rb), RHIFT_OK);
    printf("  sub-range copies: 4 writes (1 overlapping) + 2 reads, whole-buffer barriers, 248 bytes exact\n");
}

/* ---- layout `tex` (tex.slang) groups: shared by heap-full and the many-refs lists ---- */

typedef struct Res {
    RhiftBuffer ub, sb;
    RhiftTexture tex;
    RhiftTextureView view;
    RhiftSampler smp;
} Res;

/* sampler_flags: 0 = dynamic sampler (a sampler-heap slot per group) or RHIFT_BINDING_FLAG_STATIC_SAMPLER. */
static RhiftPipelineLayout tex_layout(Dev *d, uint32_t sampler_flags)
{
    RhiftLayoutBinding b[4];
    memset(b, 0, sizeof b);
    b[0].binding = GPU_SHADERS_TEX_TINT_BINDING; b[0].kind = RHIFT_BINDING_KIND_UNIFORM_BUFFER;
    b[0].flags = RHIFT_BINDING_FLAG_DYNAMIC_OFFSET;
    b[1].binding = GPU_SHADERS_TEX_ADDS_BINDING; b[1].kind = RHIFT_BINDING_KIND_STORAGE_BUFFER;
    b[1].access = RHIFT_ACCESS_READ;
    b[2].binding = GPU_SHADERS_TEX_ALBEDO_BINDING; b[2].kind = RHIFT_BINDING_KIND_TEXTURE; b[2].shape = RHIFT_SHAPE_2D;
    b[2].texel = RHIFT_TEXEL_FLOAT; b[2].texel_components = 4;
    b[3].binding = GPU_SHADERS_TEX_NEAREST_BINDING; b[3].kind = RHIFT_BINDING_KIND_SAMPLER;
    b[3].flags = sampler_flags;
    RhiftLayoutSet set = { GPU_SHADERS_TEX_TINT_SET, 4, b, 0, 0 };
    RhiftPipelineLayoutDesc ld = { sizeof ld, 0, NULL, &set, 1, 0 };
    RhiftPipelineLayout l = { 0 };
    EXPECT(api->pipeline_layout_create(d->inst, d->dev, &ld, &l), RHIFT_OK);
    return l;
}

static void res_make(Dev *d, Res *r)
{
    memset(r, 0, sizeof *r);
    r->ub = make_buffer(d, RHIFT_BUFFER_USAGE_UNIFORM, 256, RHIFT_MEMORY_UPLOAD);
    r->sb = make_buffer(d, RHIFT_BUFFER_USAGE_STORAGE, 256, RHIFT_MEMORY_DEVICE);
    RhiftTextureDesc td;
    memset(&td, 0, sizeof td);
    td.size = sizeof td;
    td.format = RHIFT_FORMAT_RGBA8_UNORM;
    td.usage = RHIFT_TEXTURE_USAGE_SAMPLED;
    td.width = 4;
    td.height = 4;
    EXPECT(api->texture_create(d->inst, d->dev, &td, &r->tex), RHIFT_OK);
    RhiftTextureViewDesc vd = { sizeof vd, 0, 0, 0, 0, 0 };
    EXPECT(api->texture_view_create(d->inst, d->dev, r->tex, &vd, &r->view), RHIFT_OK);
    RhiftSamplerDesc sd = { sizeof sd, 0, RHIFT_FILTER_NEAREST, RHIFT_FILTER_NEAREST, RHIFT_FILTER_NEAREST,
                            RHIFT_ADDRESS_CLAMP, RHIFT_ADDRESS_CLAMP, RHIFT_ADDRESS_CLAMP };
    EXPECT(api->sampler_create(d->inst, d->dev, &sd, &r->smp), RHIFT_OK);
}

/* Layout of one dynamic-offset uniform buffer only (no view-table binding: D3D12 binds it as a root descriptor). */
static RhiftPipelineLayout dyn_layout(Dev *d)
{
    RhiftLayoutBinding b;
    memset(&b, 0, sizeof b);
    b.binding = GPU_SHADERS_TEX_TINT_BINDING; b.kind = RHIFT_BINDING_KIND_UNIFORM_BUFFER;
    b.flags = RHIFT_BINDING_FLAG_DYNAMIC_OFFSET;
    RhiftLayoutSet set = { GPU_SHADERS_TEX_TINT_SET, 1, &b, 0, 0 };
    RhiftPipelineLayoutDesc ld = { sizeof ld, 0, NULL, &set, 1, 0 };
    RhiftPipelineLayout l = { 0 };
    EXPECT(api->pipeline_layout_create(d->inst, d->dev, &ld, &l), RHIFT_OK);
    return l;
}

/* entries: 4 = tex layout + dynamic sampler, 3 = tex layout + static sampler, 1 = dyn_layout */
static RhiftStatus group_make(Dev *d, RhiftPipelineLayout layout, const Res *r, uint32_t entries, RhiftBindGroup *out)
{
    RhiftBindEntry e[4];
    memset(e, 0, sizeof e);
    e[0].binding = GPU_SHADERS_TEX_TINT_BINDING; e[0].handle = r->ub.v; e[0].range = 16;
    e[1].binding = GPU_SHADERS_TEX_ADDS_BINDING; e[1].handle = r->sb.v; e[1].range = 16;
    e[2].binding = GPU_SHADERS_TEX_ALBEDO_BINDING; e[2].handle = r->view.v;
    e[3].binding = GPU_SHADERS_TEX_NEAREST_BINDING; e[3].handle = r->smp.v;
    RhiftBindGroupDesc gd = { sizeof gd, 0, layout, GPU_SHADERS_TEX_TINT_SET, entries, e, 0 };
    out->v = 0;
    return api->bind_group_create(d->inst, d->dev, &gd, out);
}

/* ---- R150: shader-visible heap full ---- */

/* Fresh instance + device with descriptor / sampler capacity; groups until refused, of layout `tex` with a dynamic
   sampler (2 descriptor slots + 1 sampler slot each) or, dyn_only, of dyn_layout (no view: the 1-slot minimum every
   group pays). The shared budget rule of both backends: fits = the exact group count on every backend + driver
   (Vulkan charges the budget itself: lavapipe's pool allocates past maxSets). */
static void heap_full_case(uint32_t adapter, uint32_t descriptors, uint32_t samplers, int dyn_only, uint32_t fits,
                           const char *full_warning)
{
    RhiftInstanceDesc id = instance_desc(g_backend, g_debug ? RHIFT_INSTANCE_FLAG_DEBUG : 0);
    RhiftInstance inst = NULL;
    EXPECT(api->instance_create(&id, &inst), RHIFT_OK);
    if (!inst) return;
    Dev d;
    if (!dev_open(&d, inst, adapter, descriptors, samplers)) {
        api->instance_destroy(inst);
        return;
    }
    RhiftDeviceCaps caps;
    memset(&caps, 0, sizeof caps);
    caps.size = sizeof caps;
    EXPECT(api->device_caps(inst, d.dev, &caps), RHIFT_OK);
    EXPECT_TRUE(caps.descriptor_capacity == descriptors && caps.sampler_capacity == samplers);
    RhiftPipelineLayout layout = dyn_only ? dyn_layout(&d) : tex_layout(&d, 0);
    uint32_t entries = dyn_only ? 1u : 4u;
    Res r;
    res_make(&d, &r);
    enum { MAX_TRY = 128 };
    RhiftBindGroup g[MAX_TRY];
    uint32_t made = 0;
    RhiftStatus last = RHIFT_OK;
    gpu_log_watch(full_warning);
    while (made < MAX_TRY) {
        last = group_make(&d, layout, &r, entries, &g[made]);
        if (last != RHIFT_OK) break;
        made++;
    }
    EXPECT(last, RHIFT_OUT_OF_MEMORY);
    EXPECT_TRUE(gpu_log_watch(NULL) >= 1);
    EXPECT_TRUE(made == fits); /* the shared budget rule: same count on every backend + driver */
    /* a freed group's slots are reused; the heap is full again after */
    if (made) {
        EXPECT(api->bind_group_destroy(inst, d.dev, g[made - 1]), RHIFT_OK);
        EXPECT(group_make(&d, layout, &r, entries, &g[made - 1]), RHIFT_OK);
        RhiftBindGroup extra;
        EXPECT(group_make(&d, layout, &r, entries, &extra), RHIFT_OUT_OF_MEMORY);
    }
    printf("  heap full (%s, descriptor_capacity %u, sampler_capacity %u): %u groups, then OUT_OF_MEMORY + WARNING\n",
           dyn_only ? "dynamic-UB-only groups" : "tex groups", descriptors, samplers, made);
    dev_close(&d); /* cascade frees the groups */
    EXPECT(api->instance_destroy(inst), RHIFT_OK);
}

static void test_heap_full(uint32_t adapter)
{
    /* view budget: 5 slots = 2 groups of 2; sampler budget: 1 slot = 1 group; groups with no view still take the
       1-slot minimum: 3 slots = 3 groups. The WARNING names the capacity. */
    heap_full_case(adapter, 5, 64, 0, 2, "full (RhiftDeviceDesc.descriptor_capacity)");
    heap_full_case(adapter, 64, 1, 0, 1, "full (RhiftDeviceDesc.sampler_capacity)");
    heap_full_case(adapter, 3, 64, 1, 3, "full (RhiftDeviceDesc.descriptor_capacity)");
}

/* ---- R157: D3D12 CPU view heap chain growth (Vulkan: plain image views, same checks) ---- */

#define RTV_VIEWS 1100u /* > RTV_CHUNK 1024 */
#define SRV_VIEWS 4200u /* > SRV_CHUNK 4096 */
#define VT 16u
static void test_view_chains(Dev *d)
{
    static const float clear[4] = { 0.2f, 0.4f, 0.6f, 1.0f };
    static const uint8_t want[4] = { 51, 102, 153, 255 };
    RhiftTextureDesc td;
    memset(&td, 0, sizeof td);
    td.size = sizeof td;
    td.format = RHIFT_FORMAT_RGBA8_UNORM;
    td.usage = RHIFT_TEXTURE_USAGE_COLOR_ATTACHMENT | RHIFT_TEXTURE_USAGE_COPY_SRC;
    td.width = VT;
    td.height = VT;
    td.flags = RHIFT_TEXTURE_FLAG_CLEAR_VALUE; /* = the clear below: no D3D12 debug clear WARNING */
    memcpy(td.clear_color, clear, sizeof td.clear_color);
    RhiftTexture rt = { 0 }, st = { 0 };
    EXPECT(api->texture_create(d->inst, d->dev, &td, &rt), RHIFT_OK);
    td.usage = RHIFT_TEXTURE_USAGE_SAMPLED;
    td.flags = 0;
    memset(td.clear_color, 0, sizeof td.clear_color);
    EXPECT(api->texture_create(d->inst, d->dev, &td, &st), RHIFT_OK);
    RhiftTextureView *v = (RhiftTextureView *)calloc(SRV_VIEWS, sizeof *v);
    if (!v) { EXPECT_TRUE(0); return; }
    RhiftTextureViewDesc vd = { sizeof vd, 0, 0, 0, 0, 0 };
    RhiftBuffer rb = make_buffer(d, RHIFT_BUFFER_USAGE_COPY_DST, 256u * VT, RHIFT_MEMORY_READBACK);
    void *m = NULL;
    EXPECT(api->buffer_map(d->inst, d->dev, rb, &m), RHIFT_OK);
    uint32_t access = 0;
    double t0 = now_ms();
    for (int round = 0; round < 2; round++) {
        int fails = 0;
        for (uint32_t i = 0; i < RTV_VIEWS; i++)
            fails += api->texture_view_create(d->inst, d->dev, rt, &vd, &v[i]) != RHIFT_OK;
        EXPECT_TRUE(fails == 0);
        /* clear through the last view (second chain heap on D3D12), read back */
        RhiftCommandList l = begin(d);
        RhiftBarrier b = barrier(RHIFT_BARRIER_KIND_TEXTURE, rt.v, access, RHIFT_ACCESS_BIT_COLOR_ATTACHMENT);
        b.flags = RHIFT_BARRIER_FLAG_DISCARD;
        EXPECT(api->cmd_barrier(d->inst, l, &b, 1), RHIFT_OK);
        RhiftColorAttachment ca;
        memset(&ca, 0, sizeof ca);
        ca.view = v[RTV_VIEWS - 1];
        ca.load_op = RHIFT_LOAD_OP_CLEAR;
        ca.store_op = RHIFT_STORE_OP_STORE;
        memcpy(ca.clear, clear, sizeof ca.clear);
        RhiftRenderingDesc rd = { sizeof rd, 0, { 0, 0, VT, VT }, &ca, 1, 0 };
        EXPECT(api->cmd_begin_rendering(d->inst, l, &rd), RHIFT_OK);
        EXPECT(api->cmd_end_rendering(d->inst, l), RHIFT_OK);
        b = barrier(RHIFT_BARRIER_KIND_TEXTURE, rt.v, RHIFT_ACCESS_BIT_COLOR_ATTACHMENT, RHIFT_ACCESS_BIT_COPY_SRC);
        EXPECT(api->cmd_barrier(d->inst, l, &b, 1), RHIFT_OK);
        access = RHIFT_ACCESS_BIT_COPY_SRC;
        RhiftBufferTextureCopy cp;
        memset(&cp, 0, sizeof cp);
        cp.size = sizeof cp;
        cp.texture = rt;
        cp.buffer = rb;
        cp.row_pitch = 256;
        EXPECT(api->cmd_copy_texture_to_buffer(d->inst, l, &cp), RHIFT_OK);
        b = barrier(RHIFT_BARRIER_KIND_BUFFER, rb.v, RHIFT_ACCESS_BIT_COPY_DST, RHIFT_ACCESS_BIT_HOST_READ);
        EXPECT(api->cmd_barrier(d->inst, l, &b, 1), RHIFT_OK);
        submit_wait(d, l);
        int bad = 0;
        for (uint32_t y = 0; m && y < VT; y++)
            for (uint32_t x = 0; x < VT; x++) bad += memcmp((const uint8_t *)m + y * 256u + x * 4u, want, 4) != 0;
        EXPECT_TRUE(m && bad == 0);
        fails = 0;
        for (uint32_t i = 0; i < RTV_VIEWS; i++) fails += api->texture_view_destroy(d->inst, d->dev, v[i]) != RHIFT_OK;
        EXPECT_TRUE(fails == 0);
        for (uint32_t i = 0; i < SRV_VIEWS; i++) {
            RhiftStatus vs = api->texture_view_create(d->inst, d->dev, st, &vd, &v[i]);
            if (vs != RHIFT_OK && !fails) printf("    sampled view %u: status %d\n", i, vs);
            fails += vs != RHIFT_OK;
        }
        EXPECT_TRUE(fails == 0);
        for (uint32_t i = 0; i < SRV_VIEWS; i++) fails += api->texture_view_destroy(d->inst, d->dev, v[i]) != RHIFT_OK;
        EXPECT_TRUE(fails == 0);
    }
    printf("  view chains: 2 rounds of %u target views (last clears exact) + %u sampled views: %.1f ms\n", RTV_VIEWS,
           SRV_VIEWS, now_ms() - t0);
    free(v);
    EXPECT(api->texture_destroy(d->inst, d->dev, rt), RHIFT_OK);
    EXPECT(api->texture_destroy(d->inst, d->dev, st), RHIFT_OK);
    EXPECT(api->buffer_destroy(d->inst, d->dev, rb), RHIFT_OK);
}

/* ---- R145: pool list slots ---- */

static void test_pool_lists(Dev *d)
{
    RhiftDeviceCaps caps;
    memset(&caps, 0, sizeof caps);
    caps.size = sizeof caps;
    EXPECT(api->device_caps(d->inst, d->dev, &caps), RHIFT_OK);
    EXPECT_TRUE(caps.max_pool_lists >= RHIFT_MAX_POOL_LISTS);
    RhiftCommandListDesc cd = { sizeof cd, 0 };

    /* max_lists 2: recording + in flight share the slots */
    RhiftCommandPoolDesc pd = { sizeof pd, 0, RHIFT_QUEUE_GRAPHICS, 2, 0 };
    RhiftCommandPool pool = { 0 };
    EXPECT(api->command_pool_create(d->inst, d->dev, &pd, &pool), RHIFT_OK);
    RhiftCommandList a = { 0 }, b = { 0 }, c = { 0 };
    EXPECT(api->command_list_begin(d->inst, pool, &cd, &a), RHIFT_OK);
    EXPECT(api->command_list_begin(d->inst, pool, &cd, &b), RHIFT_OK);
    EXPECT(api->command_list_begin(d->inst, pool, &cd, &c), RHIFT_OUT_OF_MEMORY);
    uint64_t serial = submit(d, a); /* a in flight: still holds its slot until serial completes */
    EXPECT(api->queue_wait(d->inst, d->dev, d->q, serial, RHIFT_TIMEOUT_INFINITE), RHIFT_OK);
    EXPECT(api->command_list_begin(d->inst, pool, &cd, &c), RHIFT_OK); /* a's slot reused */
    RhiftCommandList e = { 0 };
    EXPECT(api->command_list_begin(d->inst, pool, &cd, &e), RHIFT_OUT_OF_MEMORY);
    EXPECT(api->command_list_destroy(d->inst, d->dev, b), RHIFT_OK);
    EXPECT(api->command_list_begin(d->inst, pool, &cd, &e), RHIFT_OK); /* b's slot */
    EXPECT(api->command_list_destroy(d->inst, d->dev, c), RHIFT_OK);
    EXPECT(api->command_list_destroy(d->inst, d->dev, e), RHIFT_OK);
    EXPECT(api->command_pool_destroy(d->inst, d->dev, pool), RHIFT_OK);

    /* caps max_pool_lists recording at once, one more refused */
    uint32_t n = caps.max_pool_lists;
    pd.max_lists = n;
    EXPECT(api->command_pool_create(d->inst, d->dev, &pd, &pool), RHIFT_OK);
    RhiftCommandList *ls = (RhiftCommandList *)calloc(n, sizeof *ls);
    if (!ls) { EXPECT_TRUE(0); return; }
    double t0 = now_ms();
    int fails = 0;
    for (uint32_t i = 0; i < n; i++) fails += api->command_list_begin(d->inst, pool, &cd, &ls[i]) != RHIFT_OK;
    EXPECT_TRUE(fails == 0);
    EXPECT(api->command_list_begin(d->inst, pool, &cd, &e), RHIFT_OUT_OF_MEMORY);
    /* all n submitted in one batch, then the slots are free again */
    for (uint32_t i = 0; i < n; i++) fails += api->command_list_end(d->inst, ls[i]) != RHIFT_OK;
    EXPECT_TRUE(fails == 0);
    for (uint32_t i = 0; i < n; i += RHIFT_MAX_SUBMIT_LISTS) { /* RHIFT_MAX_SUBMIT_LISTS per submit */
        RhiftSubmitDesc sub;
        memset(&sub, 0, sizeof sub);
        sub.size = sizeof sub;
        sub.lists = ls + i;
        sub.list_count = n - i < RHIFT_MAX_SUBMIT_LISTS ? n - i : RHIFT_MAX_SUBMIT_LISTS;
        EXPECT(api->queue_submit(d->inst, d->q, &sub, &serial), RHIFT_OK);
    }
    EXPECT(api->queue_wait(d->inst, d->dev, d->q, serial, RHIFT_TIMEOUT_INFINITE), RHIFT_OK);
    for (uint32_t i = 0; i < n; i++) fails += api->command_list_begin(d->inst, pool, &cd, &ls[i]) != RHIFT_OK;
    EXPECT_TRUE(fails == 0);
    for (uint32_t i = 0; i < n; i++) fails += api->command_list_destroy(d->inst, d->dev, ls[i]) != RHIFT_OK;
    EXPECT_TRUE(fails == 0);
    printf("  pool lists: max_lists 2 (recording + in flight) + %u lists at once (one more OUT_OF_MEMORY), submitted in "
           "batches of %u: %.1f ms\n", n, RHIFT_MAX_SUBMIT_LISTS, now_ms() - t0);
    free(ls);
    EXPECT(api->command_pool_destroy(d->inst, d->dev, pool), RHIFT_OK);
}

/* ---- R145: lists with 1024 / 65536 distinct objects ---- */

static void refs_case(Dev *d, RhiftPipelineLayout layout, RhiftPipeline pipe, const Res *r, RhiftBindGroup *g,
                      uint32_t objects)
{
    RhiftCommandPoolDesc pd = { sizeof pd, 0, RHIFT_QUEUE_GRAPHICS, 0, objects };
    RhiftCommandPool pool = { 0 };
    EXPECT(api->command_pool_create(d->inst, d->dev, &pd, &pool), RHIFT_OK);
    RhiftBuffer unrelated = make_buffer(d, RHIFT_BUFFER_USAGE_COPY_SRC, 256, RHIFT_MEMORY_UPLOAD);
    RhiftCommandListDesc cd = { sizeof cd, 0 };
    RhiftCommandList l = { 0 };
    EXPECT(api->command_list_begin(d->inst, pool, &cd, &l), RHIFT_OK);
    uint32_t zero = 0;
    double t0 = now_ms();
    EXPECT(api->cmd_set_pipeline(d->inst, l, pipe), RHIFT_OK);
    int fails = 0;
    for (uint32_t i = 0; i + 1 < objects; i++) fails += api->cmd_bind_group(d->inst, l, 0, g[i], 1, &zero) != RHIFT_OK;
    EXPECT_TRUE(fails == 0);
    double t_bind = now_ms() - t0;
    /* again: already referenced, no new object */
    EXPECT(api->cmd_bind_group(d->inst, l, 0, g[0], 1, &zero), RHIFT_OK);
    EXPECT(api->cmd_bind_group(d->inst, l, 0, g[objects - 1], 1, &zero), RHIFT_OUT_OF_MEMORY);
    EXPECT(api->buffer_destroy(d->inst, d->dev, unrelated), RHIFT_OK); /* device epoch moves: submit scans */
    t0 = now_ms();
    submit_wait(d, l);
    double t_submit = now_ms() - t0;
    printf("  list with %u objects (%u groups + 1 pipeline), one more OUT_OF_MEMORY: bind %.1f ms, submit+wait %.1f ms\n",
           objects, objects - 1, t_bind, t_submit);
    EXPECT(api->command_pool_destroy(d->inst, d->dev, pool), RHIFT_OK);
    (void)layout;
    (void)r;
}

static void test_many_refs(Dev *d, const Blob *blobs)
{
    RhiftDeviceCaps caps;
    memset(&caps, 0, sizeof caps);
    caps.size = sizeof caps;
    EXPECT(api->device_caps(d->inst, d->dev, &caps), RHIFT_OK);
    uint32_t big = caps.max_list_objects;
    EXPECT_TRUE(big >= RHIFT_MAX_LIST_OBJECTS);
    EXPECT_TRUE(big == 65536); /* the triage target (R145); a cap change revisits this test */
    if (big > 65536) big = 65536;
    RhiftPipelineLayout layout = tex_layout(d, RHIFT_BINDING_FLAG_STATIC_SAMPLER);
    RhiftVertexStream stream = { GPU_SHADERS_TEX_VS_VERTEX_STRIDE, 0, 0 };
    RhiftVertexAttr attrs[2] = {
        { GPU_SHADERS_TEX_VS_IN_POSITION_LOCATION, GPU_SHADERS_TEX_VS_IN_POSITION_SEMANTIC_INDEX,
          GPU_SHADERS_TEX_VS_IN_POSITION_SEMANTIC, RHIFT_VERTEX_FORMAT_FLOAT32X2, GPU_SHADERS_TEX_VS_IN_POSITION_OFFSET, 0, 0 },
        { GPU_SHADERS_TEX_VS_IN_UV_LOCATION, GPU_SHADERS_TEX_VS_IN_UV_SEMANTIC_INDEX, GPU_SHADERS_TEX_VS_IN_UV_SEMANTIC,
          RHIFT_VERTEX_FORMAT_FLOAT32X2, GPU_SHADERS_TEX_VS_IN_UV_OFFSET, 0, 0 },
    };
    RhiftGraphicsPipelineDesc pd;
    memset(&pd, 0, sizeof pd);
    pd.size = sizeof pd;
    pd.layout = layout;
    pd.vertex = shader(&blobs[0], GPU_SHADERS_BLOB_TEX_VS);
    pd.fragment = shader(&blobs[1], GPU_SHADERS_BLOB_TEX_PS);
    pd.streams = &stream;
    pd.stream_count = 1;
    pd.attrs = attrs;
    pd.attr_count = 2;
    pd.cull_mode = RHIFT_CULL_NONE;
    pd.color_count = 1;
    pd.colors[0].format = RHIFT_FORMAT_RGBA8_UNORM;
    RhiftPipeline pipe = { 0 };
    EXPECT(api->graphics_pipeline_create(d->inst, d->dev, &pd, &pipe), RHIFT_OK);
    Res r;
    res_make(d, &r);
    RhiftBindGroup *g = (RhiftBindGroup *)calloc(big, sizeof *g);
    if (!g) { EXPECT_TRUE(0); return; }
    double t0 = now_ms();
    int fails = 0;
    for (uint32_t i = 0; i < big; i++) fails += group_make(d, layout, &r, 3u, &g[i]) != RHIFT_OK;
    EXPECT_TRUE(fails == 0);
    printf("  %u bind groups: %.1f ms\n", big, now_ms() - t0);
    if (!fails) {
        refs_case(d, layout, pipe, &r, g, 1024);
        refs_case(d, layout, pipe, &r, g, big);
    }
    t0 = now_ms();
    for (uint32_t i = 0; i < big; i++) fails += api->bind_group_destroy(d->inst, d->dev, g[i]) != RHIFT_OK;
    EXPECT_TRUE(fails == 0);
    printf("  %u bind groups destroyed: %.1f ms\n", big, now_ms() - t0);
    free(g);
}

int main(void)
{
    g_test = "gpu_limits";
    gpu_log_init();
    setvbuf(stdout, NULL, _IONBF, 0);
    EXPECT(rhift_get_api(RHIFT_API_VERSION_1, &api), RHIFT_OK);
    if (!api) return 255;
    g_backend = test_backend();
    int hw = test_wants_hw();
    int vk = g_backend == RHIFT_BACKEND_VULKAN;
    Blob blobs[2];
    int loaded = load_blob(GPU_SHADERS_BLOB_TEX_VS, vk, &blobs[0]);
    loaded &= load_blob(GPU_SHADERS_BLOB_TEX_PS, vk, &blobs[1]);
    EXPECT_TRUE(loaded);

    /* handle table: 65536 groups + 4200 views + 1024 lists at once (default 4096 objects) */
    RhiftInstanceDesc d = instance_desc(g_backend, RHIFT_INSTANCE_FLAG_DEBUG);
    d.max_objects = 80000;
    RhiftInstance inst = NULL;
    RhiftStatus s = api->instance_create(&d, &inst);
    g_debug = s == RHIFT_OK;
    if (s == RHIFT_UNSUPPORTED) {
        printf("  SKIP debug: DEBUG instance unsupported (debug layer not installed?); retry without\n");
        d = instance_desc(g_backend, 0);
        d.max_objects = 80000;
        s = api->instance_create(&d, &inst);
    }
    EXPECT(s, RHIFT_OK);
    if (s != RHIFT_OK) {
        fprintf(stderr, "gpu_limits: instance_create failed (%d); %d checks, %d failed\n", s, g_run, g_failed);
        return g_failed ? (g_failed > 200 ? 200 : g_failed) : 1;
    }
    uint32_t adapter = UINT32_MAX;
    if (loaded) {
        adapter = pick_adapter(api, inst, hw);
        if (adapter == UINT32_MAX) printf("  SKIP limits: no %s adapter\n", hw ? "hardware" : "software");
    }
    int ran = adapter != UINT32_MAX;
    if (ran) {
        RhiftAdapterInfo info;
        memset(&info, 0, sizeof info);
        info.size = sizeof info;
        api->adapter_info(inst, adapter, &info);
        printf("  testing adapter %u: %s\n", adapter, info.name);
        Dev dev;
        /* 65536 groups x 2 view slots (static sampler: no sampler slot) + headroom */
        if (dev_open(&dev, inst, adapter, 140000, 0)) {
            test_sub_ranges(&dev);
            test_view_chains(&dev);
            test_pool_lists(&dev);
            test_many_refs(&dev, blobs);
            dev_close(&dev);
        }
    }
    EXPECT(api->instance_destroy(inst), RHIFT_OK);
    if (ran) test_heap_full(adapter); /* own instances (the D3D12 heap pair is sized per instance + adapter) */
    for (int i = 0; i < 2; i++) free(blobs[i].bytes);

    int errors, warnings;
    gpu_log_counts(&errors, &warnings);
    EXPECT_TRUE(errors == 0);
    EXPECT_TRUE(g_log.bad_lines == 0);
    printf("gpu_limits: %d checks, %d failed (backend %s, adapter %s, debug %s, device %s, %d errors, %d warnings)\n",
           g_run, g_failed, vk ? "vulkan" : "d3d12", hw ? "hw" : "warp", g_debug ? "on" : "off", ran ? "ran" : "skipped",
           errors, warnings);
    if (g_log.live_lines) printf("  last live check: %s\n", g_log.live);
    return g_failed > 200 ? 200 : g_failed;
}
