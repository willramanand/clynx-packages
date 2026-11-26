/* G4 C11 host test (-std=c11 -Wall -Wextra -Werror -pedantic).
 * Exercises the generated `rhift.h` C ABI against `rhift.dll` / `librhift.so`:
 * 1. ABI version & semantic version query.
 * 2. Boundary negative/fuzz tests (null ptrs, wrong size_bytes, stale/double-destroyed handles,
 *    bad enums, OOB write/read, wrong-state draw outside render pass).
 * 3. Full GPU golden triangle rendering on Null, D3D12 WARP (Windows), and Vulkan 1.3 (Win + Linux),
 *    comparing tight readback pixels against `samples/triangle/golden/triangle.pam` (tolerance 0,
 *    0 debug/validation messages).
 */
#include "rhift.h"

#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#if defined(_WIN32)
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#else
#include <pthread.h>
#endif

#define CHECK(cond, msg)                                                                           \
    do {                                                                                           \
        if (!(cond)) {                                                                             \
            fprintf(stderr, "FAIL %s:%d: %s\n", __FILE__, __LINE__, (msg));                        \
            exit(1);                                                                               \
        }                                                                                          \
    } while (0)

static uint8_t *read_file_all(const char *path, size_t *out_len) {
    FILE *f = fopen(path, "rb");
    if (!f) {
        fprintf(stderr, "cannot open file: %s\n", path);
        return NULL;
    }
    if (fseek(f, 0, SEEK_END) != 0) {
        fclose(f);
        return NULL;
    }
    long sz = ftell(f);
    if (sz <= 0) {
        fclose(f);
        return NULL;
    }
    rewind(f);
    uint8_t *buf = (uint8_t *)malloc((size_t)sz);
    if (!buf) {
        fclose(f);
        return NULL;
    }
    if (fread(buf, 1, (size_t)sz, f) != (size_t)sz) {
        free(buf);
        fclose(f);
        return NULL;
    }
    fclose(f);
    *out_len = (size_t)sz;
    return buf;
}

static const uint8_t *pam_pixels(const uint8_t *pam, size_t len, size_t *out_len) {
    const char *marker = "ENDHDR\n";
    for (size_t i = 0; i + 7 <= len; ++i) {
        if (memcmp(pam + i, marker, 7) == 0) {
            *out_len = len - (i + 7);
            return pam + i + 7;
        }
    }
    return NULL;
}

static void push_f32(uint8_t *dst, size_t idx, float v) {
    memcpy(dst + idx * 4, &v, 4);
}

static void test_negative_boundaries(void) {
    CHECK(rhift_abi_version() == 1u, "ABI version must be 1");
    CHECK(rhift_get_version(NULL) == RhiftStatus_invalid_arg, "null version out");
    RhiftVersion ver;
    CHECK(rhift_get_version(&ver) == RhiftStatus_ok, "version ok");
    CHECK(ver.abi == 1u && ver.minor == 1u, "version fields");

    /* Null pointers & wrong descriptor sizes */
    RhiftInstance inst = {0};
    CHECK(rhift_instance_create(NULL, &inst) == RhiftStatus_invalid_arg, "null desc");
    RhiftInstanceDesc idesc;
    memset(&idesc, 0, sizeof(idesc));
    idesc.size_bytes = 4u; /* wrong */
    CHECK(rhift_instance_create(&idesc, &inst) == RhiftStatus_invalid_arg, "wrong size_bytes");
    CHECK(rhift_instance_create(&idesc, NULL) == RhiftStatus_invalid_arg, "null out");

    /* Bad backend enum */
    idesc.size_bytes = (uint32_t)sizeof(RhiftInstanceDesc);
    idesc.backend = (RhiftBackend)99u;
    CHECK(rhift_instance_create(&idesc, &inst) == RhiftStatus_invalid_arg, "bad backend enum");

    /* Stale / zero handles */
    RhiftInstance zero_inst = {0};
    RhiftDevice zero_dev = {0};
    CHECK(rhift_instance_destroy(zero_inst) == RhiftStatus_stale_handle, "zero inst destroy");
    CHECK(rhift_device_destroy(zero_dev) == RhiftStatus_stale_handle, "zero dev destroy");

    /* Create Null instance + device and verify double-destroy & invalid-state rejections */
    idesc.backend = RhiftBackend_null_backend;
    idesc.debug = RhiftDebugLevel_validation;
    idesc.allow_software = 1u;
    CHECK(rhift_instance_create(&idesc, &inst) == RhiftStatus_ok, "null inst create");

    uint32_t count = 0;
    CHECK(rhift_instance_adapter_count(inst, &count) == RhiftStatus_ok && count >= 1u, "null adapter count");
    RhiftAdapterInfo ainfo;
    CHECK(rhift_instance_adapter_info(inst, 0u, &ainfo) == RhiftStatus_ok, "null adapter info");
    CHECK(rhift_instance_adapter_info(inst, 999u, &ainfo) == RhiftStatus_invalid_arg, "oob adapter info");

    RhiftDeviceDesc ddesc;
    memset(&ddesc, 0, sizeof(ddesc));
    ddesc.size_bytes = (uint32_t)sizeof(RhiftDeviceDesc);
    ddesc.adapter_index = 0u;
    ddesc.frames_in_flight = 2u;
    RhiftDevice dev = {0};
    CHECK(rhift_device_create(inst, &ddesc, &dev) == RhiftStatus_ok, "null dev create");

    /* Zero-size buffer rejected */
    RhiftBufferDesc bdesc;
    memset(&bdesc, 0, sizeof(bdesc));
    bdesc.size_bytes = (uint32_t)sizeof(RhiftBufferDesc);
    bdesc.usage_bits = 1u << 5;
    bdesc.size = 0u;
    bdesc.memory = RhiftMemoryUsage_upload;
    RhiftBuffer buf = {0};
    CHECK(rhift_buffer_create(dev, &bdesc, &buf) == RhiftStatus_invalid_arg, "zero-size buf rejected");

    /* Valid buffer -> OOB write rejected -> retire -> double retire stale */
    bdesc.size = 64u;
    CHECK(rhift_buffer_create(dev, &bdesc, &buf) == RhiftStatus_ok, "buf create ok");
    uint8_t data[16] = {1, 2, 3, 4};
    CHECK(rhift_buffer_write(dev, buf, 56u, data, 16u) == RhiftStatus_invalid_arg, "oob write rejected");
    CHECK(rhift_buffer_read(dev, buf, 0u, data, 4u) == RhiftStatus_invalid_state, "read upload rejected");
    RhiftSubmission zero_sub = {0u, 0u, 0ull};
    CHECK(rhift_buffer_retire(dev, buf, zero_sub) == RhiftStatus_ok, "buf retire ok");
    CHECK(rhift_buffer_retire(dev, buf, zero_sub) == RhiftStatus_stale_handle, "double retire stale");
    CHECK(rhift_buffer_write(dev, buf, 0u, data, 4u) == RhiftStatus_stale_handle, "write after retire stale");

    /* Draw outside render pass rejected with invalid_state */
    RhiftCommandPool pool = {0};
    RhiftCommandList cl = {0};
    CHECK(rhift_command_pool_create(dev, RhiftQueueKind_graphics, &pool) == RhiftStatus_ok, "pool create");
    CHECK(rhift_command_list_begin(dev, pool, &cl) == RhiftStatus_ok, "cl begin");
    RhiftDrawArgs dargs = {3u, 1u, 0u, 0u};
    CHECK(rhift_cmd_draw(dev, cl, &dargs) == RhiftStatus_invalid_state, "draw outside pass rejected");
    CHECK(rhift_cmd_end_render_pass(dev, cl) == RhiftStatus_invalid_state, "end outside pass rejected");
    CHECK(rhift_command_list_abandon(dev, cl) == RhiftStatus_ok, "cl abandon ok");
    CHECK(rhift_command_list_abandon(dev, cl) == RhiftStatus_stale_handle, "cl double abandon stale");
    CHECK(rhift_command_pool_destroy(dev, pool) == RhiftStatus_ok, "pool destroy ok");

    CHECK(rhift_device_destroy(dev) == RhiftStatus_ok, "dev destroy ok");
    CHECK(rhift_device_destroy(dev) == RhiftStatus_stale_handle, "dev double destroy stale");
    CHECK(rhift_instance_destroy(inst) == RhiftStatus_ok, "inst destroy ok");
    CHECK(rhift_instance_destroy(inst) == RhiftStatus_stale_handle, "inst double destroy stale");
}

static void test_isolation_and_edge_cases(
    const uint8_t *vs_dxil,
    size_t vs_dxil_len,
    const uint8_t *ps_dxil,
    size_t ps_dxil_len,
    const uint8_t *vs_spv,
    size_t vs_spv_len,
    const uint8_t *ps_spv,
    size_t ps_spv_len) {
    /* 1. Uninitialized out-params are always zeroed on error */
    RhiftInstance sentinel_inst = {0xDEADBEEFCAFEBABEull};
    CHECK(rhift_instance_create(NULL, &sentinel_inst) == RhiftStatus_invalid_arg, "null inst desc");
    CHECK(sentinel_inst.raw == 0ull, "out_instance zeroed on error");

    RhiftInstanceDesc idesc;
    memset(&idesc, 0, sizeof(idesc));
    idesc.size_bytes = (uint32_t)sizeof(idesc);
    idesc.backend = RhiftBackend_null_backend;
    idesc.debug = RhiftDebugLevel_validation;
    idesc.allow_software = 1u;
    RhiftInstance inst = {0};
    CHECK(rhift_instance_create(&idesc, &inst) == RhiftStatus_ok, "inst create");

    RhiftDeviceDesc ddesc;
    memset(&ddesc, 0, sizeof(ddesc));
    ddesc.size_bytes = (uint32_t)sizeof(ddesc);
    ddesc.adapter_index = 0u;
    ddesc.frames_in_flight = 2u;
    RhiftDevice dev1 = {0}, dev2 = {0};
    CHECK(rhift_device_create(inst, &ddesc, &dev1) == RhiftStatus_ok, "dev1 create");
    CHECK(rhift_device_create(inst, &ddesc, &dev2) == RhiftStatus_ok, "dev2 create");

    /* Create resources on dev1 */
    RhiftBufferDesc bdesc;
    memset(&bdesc, 0, sizeof(bdesc));
    bdesc.size_bytes = (uint32_t)sizeof(bdesc);
    bdesc.usage_bits = (1u << 0) | (1u << 1) | (1u << 5) | (1u << 6); /* vertex | index | copy_src | copy_dst */
    bdesc.size = 5000u; /* > 4096 B chunk boundary */
    bdesc.memory = RhiftMemoryUsage_upload;
    RhiftBuffer b1 = {0}, b_dst = {0};
    CHECK(rhift_buffer_create(dev1, &bdesc, &b1) == RhiftStatus_ok, "dev1 b1 create");
    CHECK(rhift_buffer_create(dev1, &bdesc, &b_dst) == RhiftStatus_ok, "dev1 b_dst create");

    RhiftTextureDesc tdesc;
    memset(&tdesc, 0, sizeof(tdesc));
    tdesc.size_bytes = (uint32_t)sizeof(tdesc);
    tdesc.width = 16u;
    tdesc.height = 16u;
    tdesc.depth = 1u;
    tdesc.mip_levels = 1u;
    tdesc.format = RhiftFormat_rgba8_unorm;
    tdesc.usage_bits = (1u << 2) | (1u << 4);
    tdesc.clear_depth = 1.0f;
    RhiftTexture t1 = {0};
    CHECK(rhift_texture_create(dev1, &tdesc, &t1) == RhiftStatus_ok, "dev1 tex create");

    RhiftTextureViewDesc vdesc;
    memset(&vdesc, 0, sizeof(vdesc));
    vdesc.size_bytes = (uint32_t)sizeof(vdesc);
    vdesc.format = RhiftFormat_unknown;
    vdesc.base_mip = 0u;
    vdesc.mip_count = 1u;
    RhiftTextureView v1 = {0};
    CHECK(rhift_texture_view_create(dev1, t1, &vdesc, &v1) == RhiftStatus_ok, "dev1 view create");

    RhiftSamplerDesc sdesc;
    memset(&sdesc, 0, sizeof(sdesc));
    sdesc.size_bytes = (uint32_t)sizeof(sdesc);
    sdesc.min_filter = RhiftFilterMode_linear;
    sdesc.mag_filter = RhiftFilterMode_linear;
    sdesc.address_u = RhiftAddressMode_clamp_to_edge;
    sdesc.address_v = RhiftAddressMode_clamp_to_edge;
    RhiftSampler s1 = {0};
    CHECK(rhift_sampler_create(dev1, &sdesc, &s1) == RhiftStatus_ok, "dev1 sampler create");

    RhiftGraphicsPipelineDesc pdesc;
    memset(&pdesc, 0, sizeof(pdesc));
    pdesc.size_bytes = (uint32_t)sizeof(pdesc);
    pdesc.color_format = RhiftFormat_rgba8_unorm;
    pdesc.vs_dxil = vs_dxil;
    pdesc.vs_dxil_len = vs_dxil_len;
    pdesc.ps_dxil = ps_dxil;
    pdesc.ps_dxil_len = ps_dxil_len;
    pdesc.vs_spirv = vs_spv;
    pdesc.vs_spirv_len = vs_spv_len;
    pdesc.ps_spirv = ps_spv;
    pdesc.ps_spirv_len = ps_spv_len;
    pdesc.depth_stencil.format = RhiftFormat_unknown;
    pdesc.depth_stencil.compare = RhiftCompareOp_less;
    pdesc.blend.src_color = RhiftBlendFactor_one;
    pdesc.blend.dst_color = RhiftBlendFactor_zero;
    pdesc.blend.color_op = RhiftBlendOp_add;
    pdesc.blend.src_alpha = RhiftBlendFactor_one;
    pdesc.blend.dst_alpha = RhiftBlendFactor_zero;
    pdesc.blend.alpha_op = RhiftBlendOp_add;
    pdesc.blend.write_mask = 0x0Fu;
    pdesc.topology = RhiftTopology_triangle_list;
    pdesc.cull = RhiftCullMode_back;
    pdesc.front_face = RhiftFrontFace_cw;
    RhiftPipeline p1 = {0};
    CHECK(rhift_graphics_pipeline_create(dev1, &pdesc, &p1) == RhiftStatus_ok, "dev1 pipe create");

    RhiftCommandPool pool1 = {0};
    CHECK(rhift_command_pool_create(dev1, RhiftQueueKind_graphics, &pool1) == RhiftStatus_ok, "dev1 pool create");
    RhiftCommandList cl1 = {0};
    CHECK(rhift_command_list_begin(dev1, pool1, &cl1) == RhiftStatus_ok, "dev1 cl begin");

    /* 2. Two live same-backend devices: cross-device handles must return device_mismatch */
    uint8_t byte4[4] = {0xAA, 0xBB, 0xCC, 0xDD};
    RhiftSubmission zero_sub = {0u, 0u, 0ull};
    RhiftTextureView sentinel_view = {0x1234ull};
    CHECK(rhift_buffer_write(dev2, b1, 0u, byte4, 4u) == RhiftStatus_device_mismatch, "cross-dev buf write");
    CHECK(rhift_buffer_retire(dev2, b1, zero_sub) == RhiftStatus_device_mismatch, "cross-dev buf retire");
    CHECK(rhift_texture_view_create(dev2, t1, &vdesc, &sentinel_view) == RhiftStatus_device_mismatch, "cross-dev view");
    CHECK(sentinel_view.raw == 0ull, "out_view zeroed on device_mismatch");
    CHECK(rhift_texture_view_retire(dev2, v1, zero_sub) == RhiftStatus_device_mismatch, "cross-dev view retire");
    CHECK(rhift_texture_retire(dev2, t1, zero_sub) == RhiftStatus_device_mismatch, "cross-dev tex retire");
    CHECK(rhift_sampler_retire(dev2, s1, zero_sub) == RhiftStatus_device_mismatch, "cross-dev sampler retire");
    CHECK(rhift_graphics_pipeline_retire(dev2, p1, zero_sub) == RhiftStatus_device_mismatch, "cross-dev pipe retire");
    RhiftCommandList sentinel_cl = {0x5678ull};
    CHECK(rhift_command_list_begin(dev2, pool1, &sentinel_cl) == RhiftStatus_device_mismatch, "cross-dev pool begin");
    CHECK(sentinel_cl.raw == 0ull, "out_cl zeroed on device_mismatch");
    CHECK(rhift_command_pool_destroy(dev2, pool1) == RhiftStatus_device_mismatch, "cross-dev pool destroy");
    CHECK(rhift_command_list_abandon(dev2, cl1) == RhiftStatus_device_mismatch, "cross-dev cl abandon");

    /* 3. Zero-length write/read validates handles, memory kind, and OOB offset; valid 0-len succeeds */
    CHECK(rhift_buffer_write(dev1, b1, 0u, NULL, 0u) == RhiftStatus_ok, "valid 0-len write");
    CHECK(rhift_buffer_write(dev1, b1, 5001u, NULL, 0u) == RhiftStatus_invalid_arg, "oob 0-len write");
    CHECK(rhift_buffer_read(dev1, b1, 0u, NULL, 0u) == RhiftStatus_invalid_state, "wrong-mem 0-len read");
    RhiftBuffer zero_buf = {0};
    CHECK(rhift_buffer_write(dev1, zero_buf, 0u, NULL, 0u) == RhiftStatus_stale_handle, "stale 0-len write");

    /* 4. >4096 B atomic OOB write rejected up front without partial write */
    uint8_t big_buf[6000];
    memset(big_buf, 0x5A, sizeof(big_buf));
    CHECK(rhift_buffer_write(dev1, b1, 0u, big_buf, sizeof(big_buf)) == RhiftStatus_invalid_arg, "atomic >4096 oob write");
    CHECK(rhift_buffer_write(dev1, b1, 0u, big_buf, 5000u) == RhiftStatus_ok, "valid >4096 write");

    /* 5. Forged queue_id in retire rejected with queue_mismatch and handle stays live */
    RhiftSubmission forged_sub = {9999u, 0u, 1ull};
    CHECK(rhift_buffer_retire(dev1, b1, forged_sub) == RhiftStatus_queue_mismatch, "forged queue_id retire");
    CHECK(rhift_buffer_write(dev1, b1, 0u, byte4, 4u) == RhiftStatus_ok, "buf still live after queue_mismatch");

    /* 6. Exercise copy_buffer, buffer_barrier, vertex/index bind, draw_indexed, wait_idle */
    CHECK(rhift_cmd_copy_buffer(dev1, cl1, b1, 0u, b_dst, 0u, 64u) == RhiftStatus_ok, "copy_buffer");
    CHECK(rhift_cmd_buffer_barrier(dev1, cl1, b_dst, RhiftResourceState_copy_dst, RhiftResourceState_vertex_buffer) ==
              RhiftStatus_ok,
          "buffer_barrier");
    RhiftRenderPassDesc rp;
    memset(&rp, 0, sizeof(rp));
    rp.size_bytes = (uint32_t)sizeof(rp);
    rp.width = 16u;
    rp.height = 16u;
    rp.has_color = 1u;
    rp.color_view = v1;
    rp.color_load = RhiftLoadOp_clear;
    rp.color_store = RhiftStoreOp_store;
    CHECK(rhift_cmd_begin_render_pass(dev1, cl1, &rp) == RhiftStatus_ok, "begin rp indexed");
    CHECK(rhift_cmd_set_pipeline(dev1, cl1, p1) == RhiftStatus_ok, "set pipe");
    CHECK(rhift_cmd_set_vertex_buffer(dev1, cl1, 0u, b_dst, 0u, 16u) == RhiftStatus_ok, "set vb");
    CHECK(rhift_cmd_set_index_buffer(dev1, cl1, b_dst, 32u, RhiftIndexFormat_u16) == RhiftStatus_ok, "set ib");
    RhiftDrawIndexedArgs idx_args = {3u, 1u, 0u, 0, 0u};
    CHECK(rhift_cmd_draw_indexed(dev1, cl1, &idx_args) == RhiftStatus_ok, "draw_indexed");
    CHECK(rhift_cmd_end_render_pass(dev1, cl1) == RhiftStatus_ok, "end rp indexed");

    RhiftSubmission sub1 = {0u, 0u, 0ull};
    CHECK(rhift_queue_submit(dev1, cl1, &sub1) == RhiftStatus_ok, "submit indexed");
    CHECK(rhift_device_wait_idle(dev1) == RhiftStatus_ok, "wait_idle");

    /* 7. Mid-pass retirement of pipeline/view is caught cleanly by end_render_pass */
    RhiftCommandList cl2 = {0};
    CHECK(rhift_command_list_begin(dev1, pool1, &cl2) == RhiftStatus_ok, "cl2 begin");
    CHECK(rhift_cmd_begin_render_pass(dev1, cl2, &rp) == RhiftStatus_ok, "cl2 begin rp");
    CHECK(rhift_cmd_set_pipeline(dev1, cl2, p1) == RhiftStatus_ok, "cl2 set pipe");
    RhiftDrawArgs dargs = {3u, 1u, 0u, 0u};
    CHECK(rhift_cmd_draw(dev1, cl2, &dargs) == RhiftStatus_ok, "cl2 draw");
    CHECK(rhift_graphics_pipeline_retire(dev1, p1, sub1) == RhiftStatus_ok, "retire pipe mid-pass");
    CHECK(rhift_cmd_end_render_pass(dev1, cl2) == RhiftStatus_stale_handle, "end_rp catches mid-pass pipe retire");
    CHECK(rhift_command_list_abandon(dev1, cl2) == RhiftStatus_ok, "cl2 abandon");

    /* Also test mid-pass attachment view retirement */
    RhiftCommandList cl3 = {0};
    CHECK(rhift_command_list_begin(dev1, pool1, &cl3) == RhiftStatus_ok, "cl3 begin");
    CHECK(rhift_cmd_begin_render_pass(dev1, cl3, &rp) == RhiftStatus_ok, "cl3 begin rp");
    CHECK(rhift_texture_view_retire(dev1, v1, sub1) == RhiftStatus_ok, "retire view mid-pass");
    CHECK(rhift_cmd_end_render_pass(dev1, cl3) == RhiftStatus_stale_handle, "end_rp catches mid-pass view retire");
    CHECK(rhift_command_list_abandon(dev1, cl3) == RhiftStatus_ok, "cl3 abandon");

    /* 8. Cascading R-G27 device_destroy cleans unretired live view + texture + open cl cleanly */
    RhiftTextureView v_live = {0};
    CHECK(rhift_texture_view_create(dev1, t1, &vdesc, &v_live) == RhiftStatus_ok, "live view for cascade");
    RhiftCommandList cl_live = {0};
    CHECK(rhift_command_list_begin(dev1, pool1, &cl_live) == RhiftStatus_ok, "live cl for cascade");
    CHECK(rhift_sampler_retire(dev1, s1, sub1) == RhiftStatus_ok, "sampler retire");
    CHECK(rhift_device_destroy(dev1) == RhiftStatus_ok, "dev1 cascade destroy");

    /* 9. Stale handle non-aliasing across destroy_device -> create_device -> create_buffer */
    RhiftDevice dev3 = {0};
    CHECK(rhift_device_create(inst, &ddesc, &dev3) == RhiftStatus_ok, "dev3 create");
    RhiftBuffer b3 = {0};
    CHECK(rhift_buffer_create(dev3, &bdesc, &b3) == RhiftStatus_ok, "dev3 buf create");
    CHECK(b3.raw != b1.raw, "new device buffer handle must not alias destroyed dev1 buffer");
    CHECK(rhift_buffer_write(dev3, b1, 0u, byte4, 4u) == RhiftStatus_stale_handle, "old dev1 buf is stale on dev3");

    CHECK(rhift_device_destroy(dev3) == RhiftStatus_ok, "dev3 destroy");
    CHECK(rhift_device_destroy(dev2) == RhiftStatus_ok, "dev2 destroy");
    CHECK(rhift_instance_destroy(inst) == RhiftStatus_ok, "inst destroy");
}

static void run_golden_triangle(
    RhiftBackend backend,
    int want_software,
    int verify_pixels,
    const uint8_t *vs_dxil,
    size_t vs_dxil_len,
    const uint8_t *ps_dxil,
    size_t ps_dxil_len,
    const uint8_t *vs_spv,
    size_t vs_spv_len,
    const uint8_t *ps_spv,
    size_t ps_spv_len,
    const uint8_t *golden_rgba) {
    RhiftInstanceDesc idesc;
    memset(&idesc, 0, sizeof(idesc));
    idesc.size_bytes = (uint32_t)sizeof(idesc);
    idesc.backend = backend;
    idesc.debug = RhiftDebugLevel_validation;
    idesc.allow_software = 1u;
    RhiftInstance inst = {0};
    CHECK(rhift_instance_create(&idesc, &inst) == RhiftStatus_ok, "instance create");

    uint32_t acount = 0u;
    CHECK(rhift_instance_adapter_count(inst, &acount) == RhiftStatus_ok && acount > 0u, "adapter count");
    uint32_t chosen = 0u;
    if (want_software) {
        int found = 0;
        for (uint32_t i = 0u; i < acount; ++i) {
            RhiftAdapterInfo info;
            CHECK(rhift_instance_adapter_info(inst, i, &info) == RhiftStatus_ok, "adapter info");
            if (info.kind == RhiftAdapterKind_software) {
                chosen = i;
                found = 1;
                break;
            }
        }
        CHECK(found, "software adapter found");
    }

    RhiftDeviceDesc ddesc;
    memset(&ddesc, 0, sizeof(ddesc));
    ddesc.size_bytes = (uint32_t)sizeof(ddesc);
    ddesc.adapter_index = chosen;
    ddesc.frames_in_flight = 2u;
    RhiftDevice dev = {0};
    CHECK(rhift_device_create(inst, &ddesc, &dev) == RhiftStatus_ok, "device create");

    RhiftTextureDesc tdesc;
    memset(&tdesc, 0, sizeof(tdesc));
    tdesc.size_bytes = (uint32_t)sizeof(tdesc);
    tdesc.width = 64u;
    tdesc.height = 64u;
    tdesc.depth = 1u;
    tdesc.mip_levels = 1u;
    tdesc.format = RhiftFormat_rgba8_unorm;
    tdesc.usage_bits = (1u << 2) | (1u << 4); /* color_attachment | copy_src */
    tdesc.clear_color[0] = 0.2f;
    tdesc.clear_color[1] = 0.4f;
    tdesc.clear_color[2] = 0.6f;
    tdesc.clear_color[3] = 1.0f;
    tdesc.clear_depth = 1.0f;
    RhiftTexture tex = {0};
    CHECK(rhift_texture_create(dev, &tdesc, &tex) == RhiftStatus_ok, "texture create");

    RhiftTextureViewDesc vdesc;
    memset(&vdesc, 0, sizeof(vdesc));
    vdesc.size_bytes = (uint32_t)sizeof(vdesc);
    vdesc.format = RhiftFormat_unknown;
    vdesc.base_mip = 0u;
    vdesc.mip_count = 1u;
    RhiftTextureView view = {0};
    CHECK(rhift_texture_view_create(dev, tex, &vdesc, &view) == RhiftStatus_ok, "view create");

    RhiftBufferDesc rbdesc;
    memset(&rbdesc, 0, sizeof(rbdesc));
    rbdesc.size_bytes = (uint32_t)sizeof(rbdesc);
    rbdesc.usage_bits = (1u << 6); /* copy_dst */
    rbdesc.size = 64u * 256u;
    rbdesc.memory = RhiftMemoryUsage_readback;
    RhiftBuffer rb = {0};
    CHECK(rhift_buffer_create(dev, &rbdesc, &rb) == RhiftStatus_ok, "readback buf create");

    RhiftGraphicsPipelineDesc pdesc;
    memset(&pdesc, 0, sizeof(pdesc));
    pdesc.size_bytes = (uint32_t)sizeof(pdesc);
    pdesc.color_format = RhiftFormat_rgba8_unorm;
    pdesc.vs_dxil = vs_dxil;
    pdesc.vs_dxil_len = vs_dxil_len;
    pdesc.ps_dxil = ps_dxil;
    pdesc.ps_dxil_len = ps_dxil_len;
    pdesc.vs_spirv = vs_spv;
    pdesc.vs_spirv_len = vs_spv_len;
    pdesc.ps_spirv = ps_spv;
    pdesc.ps_spirv_len = ps_spv_len;
    pdesc.depth_stencil.format = RhiftFormat_unknown;
    pdesc.depth_stencil.compare = RhiftCompareOp_less;
    pdesc.blend.src_color = RhiftBlendFactor_one;
    pdesc.blend.dst_color = RhiftBlendFactor_zero;
    pdesc.blend.color_op = RhiftBlendOp_add;
    pdesc.blend.src_alpha = RhiftBlendFactor_one;
    pdesc.blend.dst_alpha = RhiftBlendFactor_zero;
    pdesc.blend.alpha_op = RhiftBlendOp_add;
    pdesc.blend.write_mask = 0x0Fu;
    pdesc.topology = RhiftTopology_triangle_list;
    pdesc.cull = RhiftCullMode_back;
    pdesc.front_face = RhiftFrontFace_cw;
    pdesc.push_constant_bytes = 40u;
    RhiftPipeline pipe = {0};
    CHECK(rhift_graphics_pipeline_create(dev, &pdesc, &pipe) == RhiftStatus_ok, "pipeline create");

    RhiftCommandPool pool = {0};
    CHECK(rhift_command_pool_create(dev, RhiftQueueKind_graphics, &pool) == RhiftStatus_ok, "pool create");
    RhiftCommandList cl = {0};
    CHECK(rhift_command_list_begin(dev, pool, &cl) == RhiftStatus_ok, "cl begin");

    CHECK(rhift_cmd_texture_barrier(dev, cl, tex, RhiftResourceState_undefined, RhiftResourceState_render_target) ==
              RhiftStatus_ok,
          "barrier to rt");

    RhiftRenderPassDesc rp;
    memset(&rp, 0, sizeof(rp));
    rp.size_bytes = (uint32_t)sizeof(rp);
    rp.width = 64u;
    rp.height = 64u;
    rp.has_color = 1u;
    rp.color_view = view;
    rp.color_load = RhiftLoadOp_clear;
    rp.color_store = RhiftStoreOp_store;
    rp.clear_color[0] = 0.2f;
    rp.clear_color[1] = 0.4f;
    rp.clear_color[2] = 0.6f;
    rp.clear_color[3] = 1.0f;
    CHECK(rhift_cmd_begin_render_pass(dev, cl, &rp) == RhiftStatus_ok, "begin rp");
    RhiftViewport vp = {0.0f, 0.0f, 64.0f, 64.0f, 0.0f, 1.0f};
    RhiftScissor sc = {0, 0, 64u, 64u};
    CHECK(rhift_cmd_set_viewport(dev, cl, &vp) == RhiftStatus_ok, "set vp");
    CHECK(rhift_cmd_set_scissor(dev, cl, &sc) == RhiftStatus_ok, "set sc");
    CHECK(rhift_cmd_set_pipeline(dev, cl, pipe) == RhiftStatus_ok, "set pipe");

    uint8_t front_pc[40];
    push_f32(front_pc, 0, 1.0f);
    push_f32(front_pc, 1, 0.8f);
    push_f32(front_pc, 2, 0.0f);
    push_f32(front_pc, 3, 1.0f);
    push_f32(front_pc, 4, -0.75f);
    push_f32(front_pc, 5, 0.75f);
    push_f32(front_pc, 6, 0.25f);
    push_f32(front_pc, 7, 0.75f);
    push_f32(front_pc, 8, -0.75f);
    push_f32(front_pc, 9, -0.50f);
    CHECK(rhift_cmd_set_push_constants(dev, cl, 0u, front_pc, 40u) == RhiftStatus_ok, "push front");
    RhiftDrawArgs dargs = {3u, 1u, 0u, 0u};
    CHECK(rhift_cmd_draw(dev, cl, &dargs) == RhiftStatus_ok, "draw front");

    /* Back-facing twin must be culled cleanly */
    uint8_t back_pc[40];
    push_f32(back_pc, 0, 1.0f);
    push_f32(back_pc, 1, 0.0f);
    push_f32(back_pc, 2, 1.0f);
    push_f32(back_pc, 3, 1.0f);
    push_f32(back_pc, 4, 0.75f);
    push_f32(back_pc, 5, -0.75f);
    push_f32(back_pc, 6, 0.75f);
    push_f32(back_pc, 7, 0.50f);
    push_f32(back_pc, 8, -0.25f);
    push_f32(back_pc, 9, -0.75f);
    CHECK(rhift_cmd_set_push_constants(dev, cl, 0u, back_pc, 40u) == RhiftStatus_ok, "push back");
    CHECK(rhift_cmd_draw(dev, cl, &dargs) == RhiftStatus_ok, "draw back");
    CHECK(rhift_cmd_end_render_pass(dev, cl) == RhiftStatus_ok, "end rp");

    CHECK(rhift_cmd_texture_barrier(dev, cl, tex, RhiftResourceState_render_target, RhiftResourceState_copy_src) ==
              RhiftStatus_ok,
          "barrier to copy_src");
    CHECK(rhift_cmd_copy_texture_to_buffer(dev, cl, tex, rb, 64u, 64u, 256u, 0ull) == RhiftStatus_ok, "copy tex2buf");

    RhiftSubmission sub = {0u, 0u, 0ull};
    CHECK(rhift_queue_submit(dev, cl, &sub) == RhiftStatus_ok, "submit");
    CHECK(rhift_queue_wait(dev, sub, 10000000000ull) == RhiftStatus_ok, "wait");

    if (verify_pixels) {
        uint8_t pixels[64u * 256u];
        CHECK(rhift_buffer_read(dev, rb, 0ull, pixels, sizeof(pixels)) == RhiftStatus_ok, "readback");
        for (size_t i = 0; i < sizeof(pixels); ++i) {
            if (pixels[i] != golden_rgba[i]) {
                fprintf(stderr, "C11 golden mismatch at byte %zu: got %u want %u\n", i, pixels[i], golden_rgba[i]);
                exit(1);
            }
        }
    }

    /* Retire in R-G27 order (view before parent texture) and verify clean collection + 0 debug messages */
    CHECK(rhift_graphics_pipeline_retire(dev, pipe, sub) == RhiftStatus_ok, "retire pipe");
    CHECK(rhift_buffer_retire(dev, rb, sub) == RhiftStatus_ok, "retire rb");
    CHECK(rhift_texture_view_retire(dev, view, sub) == RhiftStatus_ok, "retire view");
    CHECK(rhift_texture_retire(dev, tex, sub) == RhiftStatus_ok, "retire tex");

    uint64_t freed = 0, pending = 99, dbg = 99;
    CHECK(rhift_device_collect_retired(dev, &freed) == RhiftStatus_ok && freed >= 4ull, "collect retired");
    CHECK(rhift_device_pending_retire_count(dev, &pending) == RhiftStatus_ok && pending == 0ull, "pending == 0");
    CHECK(rhift_device_debug_message_count(dev, &dbg) == RhiftStatus_ok && dbg == 0ull, "0 debug messages");

    CHECK(rhift_command_pool_destroy(dev, pool) == RhiftStatus_ok, "pool destroy");
    CHECK(rhift_device_destroy(dev) == RhiftStatus_ok, "device destroy");
    CHECK(rhift_instance_destroy(inst) == RhiftStatus_ok, "instance destroy");
}

static void run_compute_and_swapchain_c11(
    RhiftBackend backend,
    int want_software,
    int verify_compute,
    const uint8_t *cs_dxil,
    size_t cs_dxil_len,
    const uint8_t *cs_spv,
    size_t cs_spv_len) {
    RhiftInstanceDesc idesc;
    memset(&idesc, 0, sizeof(idesc));
    idesc.size_bytes = (uint32_t)sizeof(idesc);
    idesc.backend = backend;
    idesc.debug = RhiftDebugLevel_validation;
    idesc.allow_software = 1u;
    RhiftInstance inst = {0};
    CHECK(rhift_instance_create(&idesc, &inst) == RhiftStatus_ok, "cs inst create");

    uint32_t acount = 0u;
    CHECK(rhift_instance_adapter_count(inst, &acount) == RhiftStatus_ok && acount > 0u, "cs adapter count");
    uint32_t chosen = 0u;
    if (want_software) {
        int found = 0;
        for (uint32_t i = 0u; i < acount; ++i) {
            RhiftAdapterInfo info;
            CHECK(rhift_instance_adapter_info(inst, i, &info) == RhiftStatus_ok, "cs adapter info");
            if (info.kind == RhiftAdapterKind_software) {
                chosen = i;
                found = 1;
                break;
            }
        }
        CHECK(found, "cs software adapter");
    }

    RhiftDeviceDesc ddesc;
    memset(&ddesc, 0, sizeof(ddesc));
    ddesc.size_bytes = (uint32_t)sizeof(ddesc);
    ddesc.adapter_index = chosen;
    ddesc.frames_in_flight = 2u;
    /* Request T0 + compute (bit 1) + swapchain (bit 6) */
    ddesc.features_mask = (1u << 0) | (1u << 1) | (1u << 4) | (1u << 5) | (1u << 6);
    RhiftDevice dev = {0};
    CHECK(rhift_device_create(inst, &ddesc, &dev) == RhiftStatus_ok, "cs dev create");

    /* 1. Compute pipeline + bind group + dispatch (256 u32s: (i * 5 + 1) * 3 + 7) */
    RhiftBufferDesc ubd;
    memset(&ubd, 0, sizeof(ubd));
    ubd.size_bytes = (uint32_t)sizeof(ubd);
    ubd.usage_bits = (1u << 5); /* copy_src */
    ubd.size = 256u * 4u;
    ubd.memory = RhiftMemoryUsage_upload;
    RhiftBuffer upload_buf = {0};
    CHECK(rhift_buffer_create(dev, &ubd, &upload_buf) == RhiftStatus_ok, "cs upload buf create");
    uint32_t init_u32[256];
    for (uint32_t i = 0u; i < 256u; ++i) {
        init_u32[i] = i * 5u + 1u;
    }
    CHECK(rhift_buffer_write(dev, upload_buf, 0u, (const uint8_t *)init_u32, sizeof(init_u32)) == RhiftStatus_ok,
          "cs upload write");

    RhiftBufferDesc pbd;
    memset(&pbd, 0, sizeof(pbd));
    pbd.size_bytes = (uint32_t)sizeof(pbd);
    pbd.usage_bits = (1u << 2); /* uniform */
    pbd.size = 256u;
    pbd.memory = RhiftMemoryUsage_upload;
    RhiftBuffer params_ubo = {0};
    CHECK(rhift_buffer_create(dev, &pbd, &params_ubo) == RhiftStatus_ok, "cs params ubo create");
    uint32_t params_data[64];
    memset(params_data, 0, sizeof(params_data));
    params_data[0] = 3u; /* mul_val = 3 */
    CHECK(rhift_buffer_write(dev, params_ubo, 0u, (const uint8_t *)params_data, sizeof(params_data)) == RhiftStatus_ok,
          "cs params write");

    RhiftBufferDesc sbd;
    memset(&sbd, 0, sizeof(sbd));
    sbd.size_bytes = (uint32_t)sizeof(sbd);
    sbd.usage_bits = (1u << 3) | (1u << 5) | (1u << 6); /* storage | copy_src | copy_dst */
    sbd.size = 256u * 4u;
    sbd.memory = RhiftMemoryUsage_device;
    RhiftBuffer storage_buf = {0};
    CHECK(rhift_buffer_create(dev, &sbd, &storage_buf) == RhiftStatus_ok, "storage buf create");

    RhiftBufferDesc rbd;
    memset(&rbd, 0, sizeof(rbd));
    rbd.size_bytes = (uint32_t)sizeof(rbd);
    rbd.usage_bits = (1u << 6); /* copy_dst */
    rbd.size = 256u * 4u;
    rbd.memory = RhiftMemoryUsage_readback;
    RhiftBuffer rb_buf = {0};
    CHECK(rhift_buffer_create(dev, &rbd, &rb_buf) == RhiftStatus_ok, "cs rb buf create");

    RhiftBindGroupLayoutEntry le[2];
    memset(le, 0, sizeof(le));
    le[0].binding = 0u;
    le[0].kind = RhiftBindingKind_uniform_buffer;
    le[0].stage_bits = 1u << 2; /* compute */
    le[1].binding = 1u;
    le[1].kind = RhiftBindingKind_storage_buffer;
    le[1].stage_bits = 1u << 2; /* compute */
    RhiftBindGroupLayoutDesc ld;
    memset(&ld, 0, sizeof(ld));
    ld.size_bytes = (uint32_t)sizeof(ld);
    ld.entry_count = 2u;
    ld.entries = le;
    RhiftBindGroupLayout bgl = {0};
    CHECK(rhift_bind_group_layout_create(dev, &ld, &bgl) == RhiftStatus_ok, "bgl create");

    RhiftBindGroupEntry ge[2];
    memset(ge, 0, sizeof(ge));
    ge[0].binding = 0u;
    ge[0].kind = RhiftBindingKind_uniform_buffer;
    ge[0].buffer = params_ubo;
    ge[0].buffer_offset = 0u;
    ge[0].buffer_size = 256u;
    ge[1].binding = 1u;
    ge[1].kind = RhiftBindingKind_storage_buffer;
    ge[1].buffer = storage_buf;
    ge[1].buffer_offset = 0u;
    ge[1].buffer_size = 256u * 4u;
    RhiftBindGroupDesc gd;
    memset(&gd, 0, sizeof(gd));
    gd.size_bytes = (uint32_t)sizeof(gd);
    gd.entry_count = 2u;
    gd.layout = bgl;
    gd.entries = ge;
    RhiftBindGroup bg = {0};
    CHECK(rhift_bind_group_create(dev, &gd, &bg) == RhiftStatus_ok, "bg create");

    RhiftComputePipelineDesc cpd;
    memset(&cpd, 0, sizeof(cpd));
    cpd.size_bytes = (uint32_t)sizeof(cpd);
    cpd.push_constant_bytes = 8u;
    cpd.cs_dxil = cs_dxil;
    cpd.cs_dxil_len = cs_dxil_len;
    cpd.cs_spirv = cs_spv;
    cpd.cs_spirv_len = cs_spv_len;
    cpd.bind_group_layout_count = 1u;
    cpd.bind_group_layouts[0] = bgl;
    RhiftComputePipeline cpipe = {0};
    CHECK(rhift_compute_pipeline_create(dev, &cpd, &cpipe) == RhiftStatus_ok, "cpipe create");

    RhiftCommandPool pool = {0};
    CHECK(rhift_command_pool_create(dev, RhiftQueueKind_graphics, &pool) == RhiftStatus_ok, "cs pool");
    RhiftCommandList cl = {0};
    CHECK(rhift_command_list_begin(dev, pool, &cl) == RhiftStatus_ok, "cs cl begin");

    CHECK(rhift_cmd_buffer_barrier(dev, cl, storage_buf, RhiftResourceState_common, RhiftResourceState_copy_dst) ==
              RhiftStatus_ok,
          "cs barrier copy_dst");
    CHECK(rhift_cmd_copy_buffer(dev, cl, upload_buf, 0u, storage_buf, 0u, 256u * 4u) == RhiftStatus_ok, "cs upload copy");
    CHECK(rhift_cmd_buffer_barrier(dev, cl, storage_buf, RhiftResourceState_copy_dst, RhiftResourceState_unordered_access) ==
              RhiftStatus_ok,
          "cs barrier uav");
    CHECK(rhift_cmd_begin_compute_pass(dev, cl) == RhiftStatus_ok, "begin compute pass");
    CHECK(rhift_cmd_set_compute_pipeline(dev, cl, cpipe) == RhiftStatus_ok, "set cpipe");
    CHECK(rhift_cmd_set_compute_bind_group(dev, cl, 0u, bg) == RhiftStatus_ok, "set cbg");
    uint32_t pc_u32[2] = {256u, 7u};
    CHECK(rhift_cmd_set_compute_push_constants(dev, cl, 0u, (const uint8_t *)pc_u32, 8u) == RhiftStatus_ok,
          "set compute pc");
    CHECK(rhift_cmd_dispatch(dev, cl, 4u, 1u, 1u) == RhiftStatus_ok, "dispatch");
    CHECK(rhift_cmd_end_compute_pass(dev, cl) == RhiftStatus_ok, "end compute pass");
    CHECK(rhift_cmd_buffer_barrier(dev, cl, storage_buf, RhiftResourceState_unordered_access, RhiftResourceState_copy_src) ==
              RhiftStatus_ok,
          "cs barrier copy_src");
    CHECK(rhift_cmd_copy_buffer(dev, cl, storage_buf, 0u, rb_buf, 0u, 256u * 4u) == RhiftStatus_ok, "cs copy");

    RhiftSubmission sub = {0u, 0u, 0ull};
    CHECK(rhift_queue_submit(dev, cl, &sub) == RhiftStatus_ok, "cs submit");
    CHECK(rhift_queue_wait(dev, sub, 10000000000ull) == RhiftStatus_ok, "cs wait");

    if (verify_compute) {
        uint32_t out_u32[256];
        memset(out_u32, 0, sizeof(out_u32));
        CHECK(rhift_buffer_read(dev, rb_buf, 0u, (uint8_t *)out_u32, sizeof(out_u32)) == RhiftStatus_ok, "cs read");
        for (uint32_t i = 0u; i < 256u; ++i) {
            uint32_t want = (i * 5u + 1u) * 3u + 7u;
            if (out_u32[i] != want) {
                fprintf(stderr, "C11 compute mismatch at %u: got %u want %u\n", i, out_u32[i], want);
                exit(1);
            }
        }
    }

    /* 2. Swapchain exercise: Null headless, Windows D3D12 DComp waitable, Linux Vulkan Wayland null rejection */
    if (backend == RhiftBackend_null_backend) {
        RhiftSwapchainDesc scd;
        memset(&scd, 0, sizeof(scd));
        scd.size_bytes = (uint32_t)sizeof(scd);
        scd.window_kind = RhiftWindowKind_headless;
        scd.width = 320u;
        scd.height = 240u;
        scd.format = RhiftFormat_rgba8_unorm;
        scd.buffer_count = 2u;
        scd.present_mode = RhiftPresentMode_fifo;
        scd.alpha_mode = RhiftAlphaMode_opaque;
        scd.waitable = 1u;
        RhiftSwapchain sc = {0};
        CHECK(rhift_swapchain_create(dev, &scd, &sc) == RhiftStatus_ok, "null sc create");
        CHECK(rhift_swapchain_wait_for_frame(dev, sc, 10000000000ull) == RhiftStatus_ok, "null sc wait");
        RhiftAcquiredImage acq;
        CHECK(rhift_swapchain_acquire(dev, sc, 10000000000ull, &acq) == RhiftStatus_ok, "null sc acq");
        CHECK(acq.status == RhiftAcquireStatus_ready, "null sc ready");
        /* Double acquire while held must be rejected */
        CHECK(rhift_swapchain_acquire(dev, sc, 10000000000ull, &acq) == RhiftStatus_invalid_state, "double acq rejected");
        /* Forged index present must be rejected */
        RhiftSubmission psub = {0u, 0u, 0ull};
        CHECK(rhift_swapchain_present(dev, sc, acq.image_index + 99u, &psub) == RhiftStatus_invalid_state,
              "forged present rejected");
        CHECK(rhift_swapchain_present(dev, sc, acq.image_index, &psub) == RhiftStatus_ok, "null sc present");
        CHECK(rhift_swapchain_acquire(dev, sc, 10000000000ull, &acq) == RhiftStatus_ok, "null sc acq2");
        CHECK(rhift_swapchain_skip(dev, sc, acq.image_index) == RhiftStatus_ok, "null sc skip");
        CHECK(rhift_swapchain_resize(dev, sc, 640u, 480u) == RhiftStatus_ok, "null sc resize");
        CHECK(rhift_swapchain_destroy(dev, sc) == RhiftStatus_ok, "null sc destroy");
        CHECK(rhift_swapchain_destroy(dev, sc) == RhiftStatus_stale_handle, "null sc double destroy");
    } else if (backend == RhiftBackend_d3d12) {
        RhiftSwapchainDesc scd;
        memset(&scd, 0, sizeof(scd));
        scd.size_bytes = (uint32_t)sizeof(scd);
        scd.window_kind = RhiftWindowKind_dcomp;
        scd.width = 256u;
        scd.height = 256u;
        scd.format = RhiftFormat_rgba8_unorm;
        scd.buffer_count = 2u;
        scd.present_mode = RhiftPresentMode_fifo;
        scd.alpha_mode = RhiftAlphaMode_premultiplied;
        scd.waitable = 1u;
        RhiftSwapchain sc = {0};
        CHECK(rhift_swapchain_create(dev, &scd, &sc) == RhiftStatus_ok, "dcomp sc create");
        size_t wh = 0u, nh = 0u;
        CHECK(rhift_swapchain_wait_handle(dev, sc, &wh) == RhiftStatus_ok && wh != 0u, "dcomp wait_handle");
        CHECK(rhift_swapchain_native_handle(dev, sc, &nh) == RhiftStatus_ok && nh != 0u, "dcomp native_handle");
        CHECK(rhift_swapchain_wait_for_frame(dev, sc, 10000000000ull) == RhiftStatus_ok, "dcomp wait_for_frame");
        RhiftAcquiredImage acq;
        CHECK(rhift_swapchain_acquire(dev, sc, 10000000000ull, &acq) == RhiftStatus_ok, "dcomp acq");
        RhiftSubmission psub = {0u, 0u, 0ull};
        CHECK(rhift_swapchain_present(dev, sc, acq.image_index, &psub) == RhiftStatus_ok, "dcomp present");
        CHECK(rhift_swapchain_resize(dev, sc, 320u, 200u) == RhiftStatus_ok, "dcomp resize");
        CHECK(rhift_swapchain_wait_for_frame(dev, sc, 10000000000ull) == RhiftStatus_ok, "dcomp wait_for_frame 2");
        CHECK(rhift_swapchain_acquire(dev, sc, 10000000000ull, &acq) == RhiftStatus_ok, "dcomp acq 2");
        CHECK(rhift_swapchain_present(dev, sc, acq.image_index, &psub) == RhiftStatus_ok, "dcomp present 2");
        CHECK(rhift_device_wait_idle(dev) == RhiftStatus_ok, "dcomp wait idle");
        CHECK(rhift_swapchain_destroy(dev, sc) == RhiftStatus_ok, "dcomp destroy");
    } else if (backend == RhiftBackend_vulkan) {
        RhiftSwapchainDesc scd;
        memset(&scd, 0, sizeof(scd));
        scd.size_bytes = (uint32_t)sizeof(scd);
        scd.window_kind = RhiftWindowKind_wayland;
        scd.width = 256u;
        scd.height = 256u;
        scd.format = RhiftFormat_rgba8_unorm;
        scd.buffer_count = 2u;
        scd.present_mode = RhiftPresentMode_fifo;
        scd.alpha_mode = RhiftAlphaMode_opaque;
        RhiftSwapchain sc = {0xBEEFull};
        RhiftStatus wst = rhift_swapchain_create(dev, &scd, &sc);
        CHECK(wst == RhiftStatus_invalid_arg || wst == RhiftStatus_invalid_state || wst == RhiftStatus_unsupported,
              "wayland null/wrong-os rejected");
        CHECK(sc.raw == 0ull, "wayland failed out zeroed");
    }

    CHECK(rhift_compute_pipeline_retire(dev, cpipe, sub) == RhiftStatus_ok, "retire cpipe");
    CHECK(rhift_bind_group_retire(dev, bg, sub) == RhiftStatus_ok, "retire bg");
    CHECK(rhift_bind_group_layout_retire(dev, bgl, sub) == RhiftStatus_ok, "retire bgl");
    CHECK(rhift_buffer_retire(dev, upload_buf, sub) == RhiftStatus_ok, "retire upload_buf");
    CHECK(rhift_buffer_retire(dev, params_ubo, sub) == RhiftStatus_ok, "retire params_ubo");
    CHECK(rhift_buffer_retire(dev, storage_buf, sub) == RhiftStatus_ok, "retire storage_buf");
    CHECK(rhift_buffer_retire(dev, rb_buf, sub) == RhiftStatus_ok, "retire rb_buf");

    uint64_t freed = 0, dbg = 99;
    CHECK(rhift_device_collect_retired(dev, &freed) == RhiftStatus_ok && freed >= 7ull, "cs collect");
    CHECK(rhift_device_debug_message_count(dev, &dbg) == RhiftStatus_ok && dbg == 0ull, "cs 0 debug msgs");
    CHECK(rhift_command_pool_destroy(dev, pool) == RhiftStatus_ok, "cs pool destroy");
    CHECK(rhift_device_destroy(dev) == RhiftStatus_ok, "cs dev destroy");
    CHECK(rhift_instance_destroy(inst) == RhiftStatus_ok, "cs inst destroy");
}

typedef struct {
    RhiftDevice dev;
    uint8_t tag;
    int iterations;
    int ok;
} WorkerArgs;

static void run_device_worker_body(WorkerArgs *w) {
    RhiftCommandPool pool = {0};
    if (rhift_command_pool_create(w->dev, RhiftQueueKind_graphics, &pool) != RhiftStatus_ok) {
        w->ok = 0;
        return;
    }
    for (int iter = 0; iter < w->iterations; ++iter) {
        RhiftBufferDesc udesc;
        memset(&udesc, 0, sizeof(udesc));
        udesc.size_bytes = (uint32_t)sizeof(udesc);
        udesc.usage_bits = (1u << 5); /* copy_src */
        udesc.size = 256u;
        udesc.memory = RhiftMemoryUsage_upload;
        RhiftBuffer ub = {0};
        if (rhift_buffer_create(w->dev, &udesc, &ub) != RhiftStatus_ok) {
            w->ok = 0;
            return;
        }

        RhiftBufferDesc rdesc;
        memset(&rdesc, 0, sizeof(rdesc));
        rdesc.size_bytes = (uint32_t)sizeof(rdesc);
        rdesc.usage_bits = (1u << 6); /* copy_dst */
        rdesc.size = 256u;
        rdesc.memory = RhiftMemoryUsage_readback;
        RhiftBuffer rb = {0};
        if (rhift_buffer_create(w->dev, &rdesc, &rb) != RhiftStatus_ok) {
            w->ok = 0;
            return;
        }

        uint8_t src[256];
        for (size_t i = 0; i < sizeof(src); ++i) {
            src[i] = (uint8_t)((w->tag + (uint8_t)iter + (uint8_t)i) & 0xFFu);
        }
        if (rhift_buffer_write(w->dev, ub, 0u, src, sizeof(src)) != RhiftStatus_ok) {
            w->ok = 0;
            return;
        }

        RhiftCommandList cl = {0};
        if (rhift_command_list_begin(w->dev, pool, &cl) != RhiftStatus_ok) {
            w->ok = 0;
            return;
        }
        if (rhift_cmd_copy_buffer(w->dev, cl, ub, 0u, rb, 0u, sizeof(src)) != RhiftStatus_ok) {
            w->ok = 0;
            return;
        }
        RhiftSubmission sub = {0u, 0u, 0ull};
        if (rhift_queue_submit(w->dev, cl, &sub) != RhiftStatus_ok) {
            w->ok = 0;
            return;
        }
        if (rhift_queue_wait(w->dev, sub, 10000000000ull) != RhiftStatus_ok) {
            w->ok = 0;
            return;
        }

        uint8_t dst[256];
        memset(dst, 0, sizeof(dst));
        if (rhift_buffer_read(w->dev, rb, 0u, dst, sizeof(dst)) != RhiftStatus_ok) {
            w->ok = 0;
            return;
        }
        if (w->tag != 0u && memcmp(src, dst, sizeof(src)) != 0) {
            w->ok = 0;
            return;
        }

        if (rhift_buffer_retire(w->dev, ub, sub) != RhiftStatus_ok ||
            rhift_buffer_retire(w->dev, rb, sub) != RhiftStatus_ok) {
            w->ok = 0;
            return;
        }
        uint64_t freed = 0u;
        if (rhift_device_collect_retired(w->dev, &freed) != RhiftStatus_ok) {
            w->ok = 0;
            return;
        }
    }
    if (rhift_device_wait_idle(w->dev) != RhiftStatus_ok) {
        w->ok = 0;
        return;
    }
    if (rhift_command_pool_destroy(w->dev, pool) != RhiftStatus_ok) {
        w->ok = 0;
        return;
    }
    w->ok = 1;
}

#if defined(_WIN32)
static DWORD WINAPI device_worker_entry(LPVOID arg) {
    run_device_worker_body((WorkerArgs *)arg);
    return 0;
}
#else
static void *device_worker_entry(void *arg) {
    run_device_worker_body((WorkerArgs *)arg);
    return NULL;
}
#endif

static void test_per_device_concurrency(RhiftBackend backend, int verify_bytes) {
    RhiftInstanceDesc idesc;
    memset(&idesc, 0, sizeof(idesc));
    idesc.size_bytes = (uint32_t)sizeof(idesc);
    idesc.backend = backend;
    idesc.debug = (backend == RhiftBackend_null_backend) ? RhiftDebugLevel_off : RhiftDebugLevel_validation;
    idesc.allow_software = 1u;
    RhiftInstance inst = {0};
    CHECK(rhift_instance_create(&idesc, &inst) == RhiftStatus_ok, "mt inst create");

    RhiftDeviceDesc ddesc;
    memset(&ddesc, 0, sizeof(ddesc));
    ddesc.size_bytes = (uint32_t)sizeof(ddesc);
    ddesc.adapter_index = 0u;
    ddesc.frames_in_flight = 2u;

    RhiftDevice dev_a = {0};
    RhiftDevice dev_b = {0};
    CHECK(rhift_device_create(inst, &ddesc, &dev_a) == RhiftStatus_ok, "mt dev_a create");
    CHECK(rhift_device_create(inst, &ddesc, &dev_b) == RhiftStatus_ok, "mt dev_b create");

    WorkerArgs wa = {dev_a, verify_bytes ? 0x31u : 0u, 16, 0};
    WorkerArgs wb = {dev_b, verify_bytes ? 0xA7u : 0u, 16, 0};

#if defined(_WIN32)
    HANDLE ta = CreateThread(NULL, 0, device_worker_entry, &wa, 0, NULL);
    HANDLE tb = CreateThread(NULL, 0, device_worker_entry, &wb, 0, NULL);
    CHECK(ta != NULL && tb != NULL, "CreateThread");
    CHECK(WaitForSingleObject(ta, 30000u) == WAIT_OBJECT_0, "join ta");
    CHECK(WaitForSingleObject(tb, 30000u) == WAIT_OBJECT_0, "join tb");
    CloseHandle(ta);
    CloseHandle(tb);
#else
    pthread_t ta, tb;
    CHECK(pthread_create(&ta, NULL, device_worker_entry, &wa) == 0, "pthread_create a");
    CHECK(pthread_create(&tb, NULL, device_worker_entry, &wb) == 0, "pthread_create b");
    CHECK(pthread_join(ta, NULL) == 0, "pthread_join a");
    CHECK(pthread_join(tb, NULL) == 0, "pthread_join b");
#endif

    CHECK(wa.ok == 1, "mt worker A succeeded");
    CHECK(wb.ok == 1, "mt worker B succeeded");

    uint64_t dbg_a = 99u, dbg_b = 99u;
    CHECK(rhift_device_debug_message_count(dev_a, &dbg_a) == RhiftStatus_ok && dbg_a == 0ull, "mt dev_a 0 debug msgs");
    CHECK(rhift_device_debug_message_count(dev_b, &dbg_b) == RhiftStatus_ok && dbg_b == 0ull, "mt dev_b 0 debug msgs");
    CHECK(rhift_device_destroy(dev_a) == RhiftStatus_ok, "mt dev_a destroy");
    CHECK(rhift_device_destroy(dev_b) == RhiftStatus_ok, "mt dev_b destroy");
    CHECK(rhift_instance_destroy(inst) == RhiftStatus_ok, "mt inst destroy");
}

int main(int argc, char **argv) {
    CHECK(argc >= 2, "usage: test_c11 <repo_root>");
    const char *root = argv[1];
    char p_vs_dxil[512], p_ps_dxil[512], p_vs_spv[512], p_ps_spv[512], p_cs_dxil[512], p_cs_spv[512], p_pam[512];
    snprintf(p_vs_dxil, sizeof(p_vs_dxil), "%s/shaders/out/triangle_vs.dxil", root);
    snprintf(p_ps_dxil, sizeof(p_ps_dxil), "%s/shaders/out/triangle_ps.dxil", root);
    snprintf(p_vs_spv, sizeof(p_vs_spv), "%s/shaders/out/triangle_vs.spv", root);
    snprintf(p_ps_spv, sizeof(p_ps_spv), "%s/shaders/out/triangle_ps.spv", root);
    snprintf(p_cs_dxil, sizeof(p_cs_dxil), "%s/shaders/out/compute_fill_cs.dxil", root);
    snprintf(p_cs_spv, sizeof(p_cs_spv), "%s/shaders/out/compute_fill_cs.spv", root);
    snprintf(p_pam, sizeof(p_pam), "%s/samples/triangle/golden/triangle.pam", root);

    size_t vs_dxil_len = 0, ps_dxil_len = 0, vs_spv_len = 0, ps_spv_len = 0, cs_dxil_len = 0, cs_spv_len = 0, pam_len = 0;
    uint8_t *vs_dxil = read_file_all(p_vs_dxil, &vs_dxil_len);
    uint8_t *ps_dxil = read_file_all(p_ps_dxil, &ps_dxil_len);
    uint8_t *vs_spv = read_file_all(p_vs_spv, &vs_spv_len);
    uint8_t *ps_spv = read_file_all(p_ps_spv, &ps_spv_len);
    uint8_t *cs_dxil = read_file_all(p_cs_dxil, &cs_dxil_len);
    uint8_t *cs_spv = read_file_all(p_cs_spv, &cs_spv_len);
    uint8_t *pam = read_file_all(p_pam, &pam_len);
    CHECK(vs_dxil && ps_dxil && vs_spv && ps_spv && cs_dxil && cs_spv && pam, "loaded shader blobs and golden PAM");

    size_t rgba_len = 0;
    const uint8_t *golden_rgba = pam_pixels(pam, pam_len, &rgba_len);
    CHECK(golden_rgba != NULL && rgba_len == 64u * 64u * 4u, "valid golden PAM");

    test_negative_boundaries();
    test_isolation_and_edge_cases(vs_dxil, vs_dxil_len, ps_dxil, ps_dxil_len, vs_spv, vs_spv_len, ps_spv, ps_spv_len);
    run_golden_triangle(RhiftBackend_null_backend, 0, 0, vs_dxil, vs_dxil_len, ps_dxil, ps_dxil_len, vs_spv, vs_spv_len,
                        ps_spv, ps_spv_len, golden_rgba);
    run_compute_and_swapchain_c11(RhiftBackend_null_backend, 0, 0, cs_dxil, cs_dxil_len, cs_spv, cs_spv_len);
    test_per_device_concurrency(RhiftBackend_null_backend, 0);
#if defined(_WIN32)
    run_golden_triangle(RhiftBackend_d3d12, 1, 1, vs_dxil, vs_dxil_len, ps_dxil, ps_dxil_len, vs_spv, vs_spv_len,
                        ps_spv, ps_spv_len, golden_rgba);
    run_compute_and_swapchain_c11(RhiftBackend_d3d12, 1, 1, cs_dxil, cs_dxil_len, cs_spv, cs_spv_len);
    test_per_device_concurrency(RhiftBackend_d3d12, 1);
#endif
    run_golden_triangle(RhiftBackend_vulkan, 0, 1, vs_dxil, vs_dxil_len, ps_dxil, ps_dxil_len, vs_spv, vs_spv_len,
                        ps_spv, ps_spv_len, golden_rgba);
    run_compute_and_swapchain_c11(RhiftBackend_vulkan, 0, 1, cs_dxil, cs_dxil_len, cs_spv, cs_spv_len);
    test_per_device_concurrency(RhiftBackend_vulkan, 1);

    free(pam);
    free(cs_spv);
    free(cs_dxil);
    free(ps_spv);
    free(vs_spv);
    free(ps_dxil);
    free(vs_dxil);
    printf("G4 C11 host test PASS (boundaries + golden triangle + compute + swapchain + MT per-device locks, 0 debug messages)\n");
    return 0;
}
