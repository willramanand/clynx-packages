/* M1 step 1.7 P / VK-1.7 GPU test: pipeline layouts (D3D12 root signature 1.1 / Vulkan set layouts + pipeline
   layout) + graphics pipelines on a real backend, through rhift.h only (static lib or RHIFT_DLL).
   RHIFT_TEST_BACKEND = d3d12 (default) | vulkan. Shaders = the lane S manifest outputs checked in under
   tests/gpu/shaders/out (tri.slang: tri_vs / attr_vs / tri_ps, push block 32 B at b0 space7; DXIL on D3D12, SPIR-V
   on Vulkan), loaded by the generated blob table relative to this source file (__FILE__: the gate compiles by full
   path). Default the software adapter (WARP / lavapipe, gate); RHIFT_TEST_ADAPTER=hw = first hardware adapter.
   Covers: push size 6 / 132 / 0 -> INVALID_ARG, duplicate binding -> INVALID_ARG, root budget -> UNSUPPORTED +
   WARNING, typed sets (dynamic UB, tables, static sampler, sparse set numbers) -> real native layout, 8 / 16 dynamic
   UBs (Vulkan: 16 may exceed maxDescriptorSetUniformBuffersDynamic -> UNSUPPORTED + WARNING), truncated / bad-magic /
   unsigned DXIL (Vulkan: short SPIR-V) + the other backend's container -> INVALID_ARG before the driver (0 errors),
   triangle + vertex-attr + VS-only + blend / topology / raster variants, layout destroyed before its pipelines, device
   destroy with live pipelines; 0 errors; clean live check (Vulkan: every device_destroy, debug or not). */
#include "gpu_common.h"
#include "gpu_blob.h"
#include "alloc_sweep.h"

static const RhiftApiV1 *api;
static int g_warnings_expected;
static uint32_t g_backend;

static RhiftShaderBlob shader(const Blob *b, uint32_t index)
{
    RhiftShaderBlob s;
    s.bytes = b->bytes;
    s.byte_size = b->size;
    s.entry = gpu_shaders_blobs[index].entry;
    return s;
}

static RhiftGraphicsPipelineDesc tri_desc(RhiftPipelineLayout layout, const Blob *vs, const Blob *ps)
{
    RhiftGraphicsPipelineDesc d;
    memset(&d, 0, sizeof d);
    d.size = sizeof d;
    d.layout = layout;
    d.vertex = shader(vs, GPU_SHADERS_BLOB_TRI_VS);
    d.fragment = shader(ps, GPU_SHADERS_BLOB_TRI_PS);
    d.color_count = 1;
    d.colors[0].format = RHIFT_FORMAT_RGBA8_UNORM;
    return d;
}

static void test_layouts(RhiftInstance inst, RhiftDevice dev)
{
    RhiftPushConstantsDesc push = { GPU_SHADERS_TRI_PUSH_SIZE, GPU_SHADERS_TRI_PUSH_D3D_SPACE,
                                    GPU_SHADERS_TRI_PUSH_D3D_REGISTER, 0 };
    RhiftPipelineLayoutDesc ld = { sizeof ld, 0, &push, NULL, 0, 0 };
    RhiftPipelineLayout l = { 0 }, bad = { 0 };
    push.size = 6;
    EXPECT(api->pipeline_layout_create(inst, dev, &ld, &bad), RHIFT_INVALID_ARG);
    push.size = 132;
    EXPECT(api->pipeline_layout_create(inst, dev, &ld, &bad), RHIFT_INVALID_ARG);
    push.size = 0;
    EXPECT(api->pipeline_layout_create(inst, dev, &ld, &bad), RHIFT_INVALID_ARG);
    EXPECT_TRUE(bad.v == 0);
    push.size = GPU_SHADERS_TRI_PUSH_SIZE;

    /* Typed sets -> a real root signature: set 0 = UB b0, dynamic UB b1 (root CBV), texture t2, read storage
       buffer t3, (u4 / u5 below), static sampler s6, dynamic sampler s7; set 2 = sampler only (its own sampler
       table). Read-write storage (buffer u4, texture u5) needs STORAGE_RW (B9, 2.4d): UNSUPPORTED, so the OK
       layout gets two read storage buffers t4 / t5 instead. */
    RhiftLayoutBinding b[8];
    memset(b, 0, sizeof b);
    b[0].binding = 0; b[0].kind = RHIFT_BINDING_KIND_UNIFORM_BUFFER;
    b[1].binding = 1; b[1].kind = RHIFT_BINDING_KIND_UNIFORM_BUFFER; b[1].flags = RHIFT_BINDING_FLAG_DYNAMIC_OFFSET;
    b[2].binding = 2; b[2].kind = RHIFT_BINDING_KIND_TEXTURE; b[2].shape = RHIFT_SHAPE_2D; b[2].texel = RHIFT_TEXEL_FLOAT;
    b[2].texel_components = 4;
    b[3].binding = 3; b[3].kind = RHIFT_BINDING_KIND_STORAGE_BUFFER; b[3].access = RHIFT_ACCESS_READ; b[3].stride = 16;
    b[4].binding = 4; b[4].kind = RHIFT_BINDING_KIND_STORAGE_BUFFER; b[4].access = RHIFT_ACCESS_READ_WRITE;
    b[5].binding = 5; b[5].kind = RHIFT_BINDING_KIND_STORAGE_TEXTURE; b[5].shape = RHIFT_SHAPE_2D;
    b[5].texel = RHIFT_TEXEL_FLOAT; b[5].texel_components = 4;
    RhiftLayoutBinding rw4 = b[4], rw5 = b[5];
    b[6].binding = 6; b[6].kind = RHIFT_BINDING_KIND_SAMPLER; b[6].flags = RHIFT_BINDING_FLAG_STATIC_SAMPLER;
    b[6].filter = RHIFT_FILTER_LINEAR; b[6].address = RHIFT_ADDRESS_WRAP;
    b[7].binding = 7; b[7].kind = RHIFT_BINDING_KIND_SAMPLER;
    RhiftLayoutBinding s2 = { 0 };
    s2.binding = 0; s2.kind = RHIFT_BINDING_KIND_SAMPLER;
    RhiftLayoutSet sets[2] = { { 0, 8, b, 0, 0 }, { 2, 1, &s2, 0, 0 } };
    RhiftPipelineLayoutDesc sd = { sizeof sd, 0, &push, sets, 2, 0 };
    EXPECT(api->pipeline_layout_create(inst, dev, &sd, &bad), RHIFT_UNSUPPORTED); /* u4 + u5 */
    b[5].kind = RHIFT_BINDING_KIND_STORAGE_BUFFER; b[5].access = RHIFT_ACCESS_READ; b[5].shape = 0; b[5].texel = 0;
    b[5].texel_components = 0;
    EXPECT(api->pipeline_layout_create(inst, dev, &sd, &bad), RHIFT_UNSUPPORTED); /* u4 */
    b[4].access = RHIFT_ACCESS_READ;
    EXPECT(api->pipeline_layout_create(inst, dev, &sd, &l), RHIFT_OK);
    EXPECT(api->pipeline_layout_destroy(inst, dev, l), RHIFT_OK);
    b[5] = rw5;
    EXPECT(api->pipeline_layout_create(inst, dev, &sd, &bad), RHIFT_UNSUPPORTED); /* u5 */
    b[4] = rw4; b[5] = rw4; b[5].binding = 5; b[5].access = RHIFT_ACCESS_READ;
    b[4].access = RHIFT_ACCESS_READ;
    EXPECT_TRUE(bad.v == 0);
    /* Per-binding stages (2.4d) -> D3D12 root visibility (VERTEX / PIXEL / ALL per parameter) / Vulkan stageFlags:
       the root signature / set layouts must still build. Create-only (no shader reads these). */
    b[0].stages = RHIFT_STAGE_VERTEX; b[1].stages = RHIFT_STAGE_FRAGMENT;
    b[2].stages = RHIFT_STAGE_FRAGMENT; b[3].stages = RHIFT_STAGE_FRAGMENT;
    b[4].stages = RHIFT_STAGE_FRAGMENT; b[5].stages = RHIFT_STAGE_FRAGMENT;
    b[6].stages = RHIFT_STAGE_FRAGMENT; b[7].stages = RHIFT_STAGE_VERTEX | RHIFT_STAGE_FRAGMENT;
    s2.stages = RHIFT_STAGE_COMPUTE;
    EXPECT(api->pipeline_layout_create(inst, dev, &sd, &l), RHIFT_OK);
    EXPECT(api->pipeline_layout_destroy(inst, dev, l), RHIFT_OK);
    for (int k = 0; k < 8; k++) b[k].stages = 0;
    s2.stages = 0;
    b[7].binding = 6; /* duplicate binding */
    EXPECT(api->pipeline_layout_create(inst, dev, &sd, &bad), RHIFT_INVALID_ARG);
    b[7].binding = 7;

    /* Root budget: push 128 B (32 DWORDs) + 17 dynamic UBs (34) = 66 > 64. */
    RhiftLayoutBinding dyn[17];
    memset(dyn, 0, sizeof dyn);
    for (uint32_t i = 0; i < 17; i++) {
        dyn[i].binding = i; dyn[i].kind = RHIFT_BINDING_KIND_UNIFORM_BUFFER;
        dyn[i].flags = RHIFT_BINDING_FLAG_DYNAMIC_OFFSET;
    }
    RhiftPushConstantsDesc big = { 128, 7, 0, 0 };
    RhiftLayoutSet dset = { 0, 17, dyn, 0, 0 };
    RhiftPipelineLayoutDesc bd = { sizeof bd, 0, &big, &dset, 1, 0 };
    int warnings_before, errors;
    gpu_log_counts(&errors, &warnings_before);
    EXPECT(api->pipeline_layout_create(inst, dev, &bd, &bad), RHIFT_UNSUPPORTED);
    int warnings_after;
    gpu_log_counts(&errors, &warnings_after);
    EXPECT_TRUE(warnings_after == warnings_before + 1);
    g_warnings_expected++;
    dset.binding_count = 8; /* within every device limit (Vulkan floor maxDescriptorSetUniformBuffersDynamic = 8) */
    EXPECT(api->pipeline_layout_create(inst, dev, &bd, &l), RHIFT_OK);
    EXPECT(api->pipeline_layout_destroy(inst, dev, l), RHIFT_OK);
    dset.binding_count = 16; /* 64: fits the root budget exactly; Vulkan: the device's dynamic-UB limit decides */
    l.v = 0;
    gpu_log_counts(&errors, &warnings_before);
    RhiftStatus s16 = api->pipeline_layout_create(inst, dev, &bd, &l);
    gpu_log_counts(&errors, &warnings_after);
    if (g_backend == RHIFT_BACKEND_VULKAN && s16 == RHIFT_UNSUPPORTED) {
        printf("  16 dynamic uniform buffers over this device's limit: UNSUPPORTED (allowed on Vulkan)\n");
        EXPECT_TRUE(warnings_after == warnings_before + 1);
        EXPECT_TRUE(l.v == 0);
        g_warnings_expected++;
    } else {
        EXPECT(s16, RHIFT_OK);
        EXPECT(api->pipeline_layout_destroy(inst, dev, l), RHIFT_OK);
    }
}

static void test_pipelines(RhiftInstance inst, RhiftDevice dev, const Blob *vs, const Blob *avs, const Blob *ps,
                           const Blob *vs_other)
{
    RhiftPushConstantsDesc push = { GPU_SHADERS_TRI_PUSH_SIZE, GPU_SHADERS_TRI_PUSH_D3D_SPACE,
                                    GPU_SHADERS_TRI_PUSH_D3D_REGISTER, 0 };
    RhiftPipelineLayoutDesc ld = { sizeof ld, 0, &push, NULL, 0, 0 };
    RhiftPipelineLayout layout = { 0 };
    EXPECT(api->pipeline_layout_create(inst, dev, &ld, &layout), RHIFT_OK);

    /* The 1.8 / 1.11 triangle pipeline. */
    RhiftGraphicsPipelineDesc pd = tri_desc(layout, vs, ps);
    RhiftPipeline tri = { 0 }, bad = { 0 };
    EXPECT(api->graphics_pipeline_create(inst, dev, &pd, &tri), RHIFT_OK);
    EXPECT_TRUE(tri.v != 0);

    /* H.1 A1: both blobs at an odd address (host bytes: any alignment); the driver gets aligned copies (Vulkan pCode
       is uint32_t*; the validation layer flags a misaligned one). */
    {
        uint8_t *odd_vs = (uint8_t *)malloc(vs->size + 1), *odd_ps = (uint8_t *)malloc(ps->size + 1);
        EXPECT_TRUE(odd_vs != NULL && odd_ps != NULL);
        if (odd_vs && odd_ps) {
            memcpy(odd_vs + 1, vs->bytes, vs->size);
            memcpy(odd_ps + 1, ps->bytes, ps->size);
            RhiftGraphicsPipelineDesc od = pd;
            od.vertex.bytes = odd_vs + 1;
            od.fragment.bytes = odd_ps + 1;
            RhiftPipeline odd = { 0 };
            EXPECT(api->graphics_pipeline_create(inst, dev, &od, &odd), RHIFT_OK);
            if (odd.v) EXPECT(api->pipeline_destroy(inst, dev, odd), RHIFT_OK);
        }
        free(odd_vs);
        free(odd_ps);
    }

    /* Container checks before the driver (no ERROR line). */
    uint8_t *copy = (uint8_t *)malloc(vs->size);
    if (copy) {
        memcpy(copy, vs->bytes, vs->size);
        pd.vertex.bytes = copy;
        pd.vertex.byte_size = vs->size - 1; /* truncated: header size != byte_size */
        EXPECT(api->graphics_pipeline_create(inst, dev, &pd, &bad), RHIFT_INVALID_ARG);
        pd.vertex.byte_size = vs->size;
        copy[0] = 'X'; /* bad magic */
        EXPECT(api->graphics_pipeline_create(inst, dev, &pd, &bad), RHIFT_INVALID_ARG);
        copy[0] = vs->bytes[0];
        if (g_backend == RHIFT_BACKEND_VULKAN)
            pd.vertex.byte_size = 16; /* SPIR-V shorter than its 5-word header */
        else
            memset(copy + 4, 0, 16); /* unsigned (zero digest) */
        EXPECT(api->graphics_pipeline_create(inst, dev, &pd, &bad), RHIFT_INVALID_ARG);
        EXPECT_TRUE(bad.v == 0);
        free(copy);
    }
    pd.vertex = shader(vs_other, GPU_SHADERS_BLOB_TRI_VS); /* the other backend's container (SPIR-V / DXIL) */
    EXPECT(api->graphics_pipeline_create(inst, dev, &pd, &bad), RHIFT_INVALID_ARG);
    pd.vertex = shader(vs, GPU_SHADERS_BLOB_TRI_VS);

    /* Vertex-attribute pipeline from the generated vertex layout. */
    RhiftVertexStream stream = { GPU_SHADERS_ATTR_VS_VERTEX_STRIDE, 0, 0 };
    RhiftVertexAttr attrs[2] = {
        { GPU_SHADERS_ATTR_VS_IN_POSITION_LOCATION, GPU_SHADERS_ATTR_VS_IN_POSITION_SEMANTIC_INDEX,
          GPU_SHADERS_ATTR_VS_IN_POSITION_SEMANTIC, RHIFT_VERTEX_FORMAT_FLOAT32X2, GPU_SHADERS_ATTR_VS_IN_POSITION_OFFSET,
          0, 0 },
        { GPU_SHADERS_ATTR_VS_IN_UV_LOCATION, GPU_SHADERS_ATTR_VS_IN_UV_SEMANTIC_INDEX, GPU_SHADERS_ATTR_VS_IN_UV_SEMANTIC,
          RHIFT_VERTEX_FORMAT_FLOAT32X2, GPU_SHADERS_ATTR_VS_IN_UV_OFFSET, 0, 0 },
    };
    RhiftGraphicsPipelineDesc ad = tri_desc(layout, avs, ps);
    ad.vertex.entry = gpu_shaders_blobs[GPU_SHADERS_BLOB_ATTR_VS].entry;
    ad.streams = &stream; ad.stream_count = 1;
    ad.attrs = attrs; ad.attr_count = 2;
    RhiftPipeline attr = { 0 };
    EXPECT(api->graphics_pipeline_create(inst, dev, &ad, &attr), RHIFT_OK);

    /* VS-only, blend / topology / raster / format variants. */
    RhiftPipeline v[6];
    memset(v, 0, sizeof v);
    pd = tri_desc(layout, vs, ps);
    memset(&pd.fragment, 0, sizeof pd.fragment);
    EXPECT(api->graphics_pipeline_create(inst, dev, &pd, &v[0]), RHIFT_OK);
    pd = tri_desc(layout, vs, ps);
    pd.colors[0].blend = RHIFT_BLEND_ALPHA;
    pd.colors[0].format = RHIFT_FORMAT_BGRA8_SRGB;
    EXPECT(api->graphics_pipeline_create(inst, dev, &pd, &v[1]), RHIFT_OK);
    pd.colors[0].blend = RHIFT_BLEND_PREMULTIPLIED;
    pd.colors[0].format = RHIFT_FORMAT_RGBA16_FLOAT;
    pd.color_count = 2;
    pd.colors[1].format = RHIFT_FORMAT_R32_UINT;
    EXPECT(api->graphics_pipeline_create(inst, dev, &pd, &v[2]), RHIFT_OK);
    pd = tri_desc(layout, vs, ps);
    pd.topology = RHIFT_TOPOLOGY_LINE_LIST;
    pd.fill_mode = RHIFT_FILL_WIREFRAME;
    pd.cull_mode = RHIFT_CULL_BACK;
    pd.front_face = RHIFT_FRONT_FACE_CW;
    EXPECT(api->graphics_pipeline_create(inst, dev, &pd, &v[3]), RHIFT_OK);
    pd.topology = RHIFT_TOPOLOGY_POINT_LIST;
    pd.cull_mode = RHIFT_CULL_FRONT;
    EXPECT(api->graphics_pipeline_create(inst, dev, &pd, &v[4]), RHIFT_OK);
    pd.topology = RHIFT_TOPOLOGY_TRIANGLE_STRIP;
    EXPECT(api->graphics_pipeline_create(inst, dev, &pd, &v[5]), RHIFT_OK);
    pd.depth_format = RHIFT_FORMAT_R32_FLOAT;
    EXPECT(api->graphics_pipeline_create(inst, dev, &pd, &bad), RHIFT_UNSUPPORTED);
    pd.depth_format = 0;

    /* 2.4f CUSTOM blend on the real driver: every supported factor in every slot it may take, every op (MIN / MAX
       with factors the backends replace), write masks, a reserved factor, and per-target state vs the caps. */
    {
        const RhiftColorTarget add = { RHIFT_FORMAT_RGBA8_UNORM, RHIFT_BLEND_CUSTOM, RHIFT_BLEND_FACTOR_ONE,
                                       RHIFT_BLEND_FACTOR_ONE, RHIFT_BLEND_OP_ADD, RHIFT_BLEND_FACTOR_ONE,
                                       RHIFT_BLEND_FACTOR_ZERO, RHIFT_BLEND_OP_ADD, 0, 0 };
        RhiftGraphicsPipelineDesc bd = tri_desc(layout, vs, ps);
        RhiftColorTarget *ct = &bd.colors[0];
        RhiftPipeline p = { 0 };
        int made = 0;
        for (uint32_t f = RHIFT_BLEND_FACTOR_ZERO; f <= RHIFT_BLEND_FACTOR_SRC_ALPHA_SATURATE; f++) {
            int color = f == RHIFT_BLEND_FACTOR_SRC_COLOR || f == RHIFT_BLEND_FACTOR_ONE_MINUS_SRC_COLOR ||
                        f == RHIFT_BLEND_FACTOR_DST_COLOR || f == RHIFT_BLEND_FACTOR_ONE_MINUS_DST_COLOR;
            for (int s = 0; s < 4; s++) {
                if (s >= 2 && color) continue; /* INVALID_ARG (abi_test) */
                *ct = add;
                if (s == 0) ct->src_color = f;
                if (s == 1) ct->dst_color = f;
                if (s == 2) ct->src_alpha = f;
                if (s == 3) ct->dst_alpha = f;
                ct->color_op = RHIFT_BLEND_OP_ADD + (f + (uint32_t)s) % 5; /* every op shows up */
                ct->alpha_op = RHIFT_BLEND_OP_ADD + (f + (uint32_t)s + 2) % 5;
                ct->write_disable = (f + (uint32_t)s) & 0xF;
                EXPECT(api->graphics_pipeline_create(inst, dev, &bd, &p), RHIFT_OK);
                EXPECT(api->pipeline_destroy(inst, dev, p), RHIFT_OK);
                made++;
            }
        }
        EXPECT_TRUE(made == 4 * 11 - 2 * 4);
        *ct = add;
        ct->dst_color = RHIFT_BLEND_FACTOR_SRC1_COLOR; /* dual source: reserved */
        EXPECT(api->graphics_pipeline_create(inst, dev, &bd, &bad), RHIFT_UNSUPPORTED);
        ct->dst_color = RHIFT_BLEND_FACTOR_CONSTANT;
        EXPECT(api->graphics_pipeline_create(inst, dev, &bd, &bad), RHIFT_UNSUPPORTED);
        /* Two targets that differ only in write_disable: per-target state -> needs INDEPENDENT_BLEND. */
        RhiftDeviceCaps caps;
        memset(&caps, 0, sizeof caps);
        caps.size = sizeof caps;
        EXPECT(api->device_caps(inst, dev, &caps), RHIFT_OK);
        int indep = (caps.flags & RHIFT_CAPS_FLAG_INDEPENDENT_BLEND) != 0;
        *ct = add;
        bd.color_count = 2;
        bd.colors[1] = add;
        bd.colors[1].format = RHIFT_FORMAT_RGBA16_FLOAT; /* format may differ either way */
        EXPECT(api->graphics_pipeline_create(inst, dev, &bd, &p), RHIFT_OK);
        EXPECT(api->pipeline_destroy(inst, dev, p), RHIFT_OK);
        bd.colors[1].write_disable = RHIFT_WRITE_DISABLE_A;
        RhiftStatus st = api->graphics_pipeline_create(inst, dev, &bd, &p);
        EXPECT(st, indep ? RHIFT_OK : RHIFT_UNSUPPORTED);
        if (st == RHIFT_OK) EXPECT(api->pipeline_destroy(inst, dev, p), RHIFT_OK);
        printf("  custom blend: %d pipelines, independent blend %s\n", made, indep ? "yes" : "no");
    }

    /* Layout destroyed first: its pipelines stay usable + destroyable. */
    EXPECT(api->pipeline_layout_destroy(inst, dev, layout), RHIFT_OK);
    EXPECT(api->graphics_pipeline_create(inst, dev, &pd, &bad), RHIFT_STALE_HANDLE);
    EXPECT(api->pipeline_destroy(inst, dev, tri), RHIFT_OK);
    EXPECT(api->pipeline_destroy(inst, dev, tri), RHIFT_STALE_HANDLE);
    EXPECT(api->pipeline_destroy(inst, dev, v[0]), RHIFT_OK);
    /* attr + v[1..5] stay live for the device-destroy cascade. */
    (void)attr;
}

/* live: device_destroy logs a live-object check (D3D12: DEBUG only; Vulkan: always). */
/* H.1 C5: static samplers do not draw on the dynamic sampler budget (D3D12: root signature static samplers; Vulkan:
   immutable samplers still take pool SAMPLER descriptors, so the pool reserves one per set). A device with
   sampler_capacity 1 makes 48 groups of a static-sampler-only set (0 entries) - each OK, no ERROR / WARNING (the
   old pool held 1 SAMPLER descriptor: the 2nd group was "descriptor pool full"). */
static void test_static_sampler_groups(RhiftInstance inst, uint32_t adapter)
{
    enum { N = 48 };
    RhiftDeviceDesc dd = device_desc(adapter);
    dd.descriptor_capacity = 64;
    dd.sampler_capacity = 1;
    RhiftDevice dev = { 0 };
    EXPECT(api->device_create(inst, &dd, &dev), RHIFT_OK);
    RhiftLayoutBinding st;
    memset(&st, 0, sizeof st);
    st.binding = 0; st.kind = RHIFT_BINDING_KIND_SAMPLER; st.flags = RHIFT_BINDING_FLAG_STATIC_SAMPLER;
    st.filter = RHIFT_FILTER_LINEAR; st.address = RHIFT_ADDRESS_CLAMP;
    RhiftLayoutSet set = { 0, 1, &st, 0, 0 };
    RhiftPushConstantsDesc push = { 16, 0, 7, 0 }; /* D3D slot b7: clear of (set 0, binding 0) */
    RhiftPipelineLayoutDesc ld = { sizeof ld, 0, &push, &set, 1, 0 };
    RhiftPipelineLayout l = { 0 };
    EXPECT(api->pipeline_layout_create(inst, dev, &ld, &l), RHIFT_OK);
    int errors0, warnings0, errors1, warnings1;
    gpu_log_counts(&errors0, &warnings0);
    RhiftBindGroupDesc gd;
    memset(&gd, 0, sizeof gd);
    gd.size = sizeof gd;
    gd.layout = l;
    gd.set = 0;
    static RhiftBindGroup g[N];
    int made = 0;
    for (int i = 0; i < N; i++) {
        memset(&g[i], 0, sizeof g[i]);
        RhiftStatus s = api->bind_group_create(inst, dev, &gd, &g[i]);
        if (g_sweeping) EXPECT(s, RHIFT_OK);
        made += s == RHIFT_OK;
    }
    gpu_log_counts(&errors1, &warnings1);
    printf("  %d / %d static-sampler groups with sampler_capacity 1\n", made, N);
    EXPECT_TRUE(made == N);
    EXPECT_TRUE(errors1 == errors0 && warnings1 == warnings0);
    EXPECT(api->device_destroy(inst, dev), RHIFT_OK);
}

static void test_device(RhiftInstance inst, uint32_t adapter, int live, const Blob *blobs)
{
    RhiftDeviceDesc dd = device_desc(adapter);
    RhiftDevice dev = { 0 };
    int live_before = g_log.live_lines;
    EXPECT(api->device_create(inst, &dd, &dev), RHIFT_OK);
    double t0 = now_ms();
    test_layouts(inst, dev);
    test_pipelines(inst, dev, &blobs[0], &blobs[1], &blobs[2], &blobs[3]);
    printf("  pipeline suite on one device: %.1f ms\n", now_ms() - t0);
    /* Live pipelines + a live layout at device destroy. */
    RhiftPushConstantsDesc push = { 16, 0, 0, 0 };
    RhiftPipelineLayoutDesc ld = { sizeof ld, 0, &push, NULL, 0, 0 };
    RhiftPipelineLayout l = { 0 };
    EXPECT(api->pipeline_layout_create(inst, dev, &ld, &l), RHIFT_OK);
    EXPECT(api->device_destroy(inst, dev), RHIFT_OK);
    if (live) {
        EXPECT_TRUE(g_log.live_lines == live_before + 1);
        EXPECT_TRUE(strstr(g_log.live, ": 0 leaked (") != NULL);
    }
    EXPECT(api->pipeline_layout_destroy(inst, dev, l), RHIFT_STALE_HANDLE);
    test_static_sampler_groups(inst, adapter); /* own device: after the live-line checks above */
}

/* H.2e alloc sweep bodies (alloc_sweep.h): the suite's parts on the sweep's device / adapter. */
static const Blob *g_sweep_blobs;
static void sweep_pipelines(RhiftInstance inst, RhiftDevice dev)
{
    test_pipelines(inst, dev, &g_sweep_blobs[0], &g_sweep_blobs[1], &g_sweep_blobs[2], &g_sweep_blobs[3]);
}
static void sweep_static_samplers(RhiftInstance inst, RhiftDevice dev)
{
    (void)dev;
    test_static_sampler_groups(inst, g_sweep_adapter);
}

int main(void)
{
    g_test = "gpu_pipeline";
    gpu_log_init();
    setvbuf(stdout, NULL, _IONBF, 0);
    EXPECT(rhift_get_api(RHIFT_API_VERSION_1, &api), RHIFT_OK);
    if (!api) return 255;
    uint32_t backend = test_backend();
    g_backend = backend;
    int hw = test_wants_hw();

    /* Blobs: tri_vs, attr_vs, tri_ps in the backend's container + tri_vs in the other one (manifest outputs). */
    int vk = backend == RHIFT_BACKEND_VULKAN;
    Blob blobs[4];
    int loaded = load_blob(GPU_SHADERS_BLOB_TRI_VS, vk, &blobs[0]);
    loaded &= load_blob(GPU_SHADERS_BLOB_ATTR_VS, vk, &blobs[1]);
    loaded &= load_blob(GPU_SHADERS_BLOB_TRI_PS, vk, &blobs[2]);
    loaded &= load_blob(GPU_SHADERS_BLOB_TRI_VS, !vk, &blobs[3]);
    EXPECT_TRUE(loaded);

    RhiftInstanceDesc d = instance_desc(backend, RHIFT_INSTANCE_FLAG_DEBUG);
    RhiftInstance inst = NULL;
    RhiftStatus s = api->instance_create(&d, &inst);
    int debug = s == RHIFT_OK;
    if (s == RHIFT_UNSUPPORTED) {
        printf("  SKIP debug: DEBUG instance unsupported (debug layer not installed?); retry without\n");
        d = instance_desc(backend, 0);
        s = api->instance_create(&d, &inst);
    }
    EXPECT(s, RHIFT_OK);
    if (s != RHIFT_OK) {
        fprintf(stderr, "gpu_pipeline: instance_create failed (%d); %d checks, %d failed\n", s, g_run, g_failed);
        return g_failed ? (g_failed > 200 ? 200 : g_failed) : 1;
    }

    if (s == RHIFT_OK && loaded && sweep_env_on("RHIFT_TEST_ALLOC_SWEEP")) {
        EXPECT(api->instance_destroy(inst), RHIFT_OK);
        g_sweep_blobs = blobs;
        static const char *const names[] = { "layouts", "pipelines", "static_samplers" };
        static const SweepBody bodies[] = { test_layouts, sweep_pipelines, sweep_static_samplers };
        int f = sweep_all(api, backend, debug ? RHIFT_INSTANCE_FLAG_DEBUG : 0, hw, names, bodies, 3);
        for (int i = 0; i < 4; i++) free(blobs[i].bytes);
        return g_failed ? (g_failed > 200 ? 200 : g_failed) : f;
    }
    uint32_t adapter = UINT32_MAX;
    if (loaded) {
        adapter = pick_adapter(api, inst, hw);
        if (adapter == UINT32_MAX) printf("  SKIP pipeline: no %s adapter\n", hw ? "hardware" : "software");
    }
    int ran = adapter != UINT32_MAX;
    if (ran) {
        RhiftAdapterInfo info;
        memset(&info, 0, sizeof info);
        info.size = sizeof info;
        api->adapter_info(inst, adapter, &info);
        printf("  testing adapter %u: %s\n", adapter, info.name);
        test_device(inst, adapter, debug || vk, blobs);
    }
    EXPECT(api->instance_destroy(inst), RHIFT_OK);
    for (int i = 0; i < 4; i++) free(blobs[i].bytes);

    int errors, warnings;
    gpu_log_counts(&errors, &warnings);
    EXPECT_TRUE(errors == 0);
    EXPECT_TRUE(g_log.bad_lines == 0);
    printf("gpu_pipeline: %d checks, %d failed (backend %s, adapter %s, debug %s, device %s, %d errors, %d warnings, "
           "%d expected)\n",
           g_run, g_failed, backend == RHIFT_BACKEND_D3D12 ? "d3d12" : "vulkan", hw ? "hw" : "warp",
           debug ? "on" : "off", ran ? "ran" : "skipped", errors, warnings, g_warnings_expected);
    if (g_log.live_lines) printf("  last live check: %s\n", g_log.live);
    return g_failed > 200 ? 200 : g_failed;
}
