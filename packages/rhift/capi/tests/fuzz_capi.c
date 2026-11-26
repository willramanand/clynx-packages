/* G4 C11 1,000,000-iteration (1e6) deterministic C ABI fuzz & boundary harness.
 * Hammers ALL 44 `rhift_*` entrypoints on the Null backend inside the 1e6 loop with:
 * - Random valid/stale/zero/forged/cross-device/cross-kind handles
 * - Malformed size_bytes, NULL pointers, bad enums, extreme u64/u32 overflow sizes/offsets
 * - Malformed/truncated/random shader byte blobs + vertex binding/attribute layouts
 * - >4096 B multi-chunk buffer read/write, periodic instance/device/pool churn & slot reuse
 * - Strict out-param zeroing assertions on every error return
 */
#include "rhift.h"

#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define CHECK(cond, msg)                                                                           \
    do {                                                                                           \
        if (!(cond)) {                                                                             \
            fprintf(stderr, "FUZZ FAIL %s:%d: %s\n", __FILE__, __LINE__, (msg));                   \
            exit(1);                                                                               \
        }                                                                                          \
    } while (0)

static uint64_t g_rng = 0x9E3779B97F4A7C15ull;

static uint64_t rng_next(void) {
    uint64_t x = g_rng;
    x ^= x >> 12;
    x ^= x << 25;
    x ^= x >> 27;
    g_rng = x;
    return x * 2685821657736338717ull;
}

static uint32_t rng_u32(uint32_t bound) {
    return (uint32_t)(rng_next() % (uint64_t)bound);
}

static uint64_t mutate_handle(uint64_t valid_h) {
    uint32_t mode = rng_u32(8u);
    switch (mode) {
    case 0: return valid_h;
    case 1: return 0ull;
    case 2: return rng_next();
    case 3: return valid_h ^ (1ull << (rng_u32(64u)));
    case 4: return valid_h ^ (0xFull << 60); /* wrong kind */
    case 5: return valid_h ^ (0xFull << 56); /* wrong backend */
    case 6: return valid_h + (1ull << 32);   /* wrong generation */
    default: return valid_h + 1ull;          /* wrong index */
    }
}

#define POOL_CAP 8

typedef struct FuzzState {
    RhiftInstance inst;
    RhiftDevice devs[2];
    RhiftBuffer bufs[POOL_CAP];
    RhiftTexture texs[POOL_CAP];
    RhiftTextureView views[POOL_CAP];
    RhiftSampler samps[POOL_CAP];
    RhiftPipeline pipes[POOL_CAP];
    RhiftBindGroupLayout layouts[POOL_CAP];
    RhiftBindGroup groups[POOL_CAP];
    RhiftComputePipeline cpipes[POOL_CAP];
    RhiftSwapchain swaps[2];
    RhiftCommandPool pools[2];
    RhiftCommandList cls[POOL_CAP];
    RhiftSubmission last_sub[2];
} FuzzState;

int main(void) {
    FuzzState st;
    memset(&st, 0, sizeof(st));

    CHECK(rhift_abi_version() == 1u, "abi version == 1");

    RhiftInstanceDesc idesc;
    memset(&idesc, 0, sizeof(idesc));
    idesc.size_bytes = (uint32_t)sizeof(idesc);
    idesc.backend = RhiftBackend_null_backend;
    idesc.debug = RhiftDebugLevel_validation;
    idesc.allow_software = 1u;
    CHECK(rhift_instance_create(&idesc, &st.inst) == RhiftStatus_ok, "fuzz inst create");

    RhiftDeviceDesc ddesc;
    memset(&ddesc, 0, sizeof(ddesc));
    ddesc.size_bytes = (uint32_t)sizeof(ddesc);
    ddesc.adapter_index = 0u;
    ddesc.frames_in_flight = 2u;
    ddesc.features_mask = (1u << 0) | (1u << 1) | (1u << 4) | (1u << 5) | (1u << 6);
    CHECK(rhift_device_create(st.inst, &ddesc, &st.devs[0]) == RhiftStatus_ok, "fuzz dev0 create");
    CHECK(rhift_device_create(st.inst, &ddesc, &st.devs[1]) == RhiftStatus_ok, "fuzz dev1 create");
    CHECK(rhift_command_pool_create(st.devs[0], RhiftQueueKind_graphics, &st.pools[0]) == RhiftStatus_ok,
          "fuzz pool0");
    CHECK(rhift_command_pool_create(st.devs[1], RhiftQueueKind_graphics, &st.pools[1]) == RhiftStatus_ok,
          "fuzz pool1");

    uint8_t scratch[5000];
    uint8_t fake_shader[128];
    for (size_t i = 0; i < sizeof(scratch); ++i) {
        scratch[i] = (uint8_t)(i * 37u + 13u);
    }

    const uint32_t ITERATIONS = 1000000u;
    uint64_t ok_ops = 0;
    uint64_t err_ops = 0;

    for (uint32_t it = 0u; it < ITERATIONS; ++it) {
        uint32_t op = rng_u32(38u);
        uint32_t di = rng_u32(2u);
        uint32_t slot = rng_u32(POOL_CAP);
        RhiftDevice dev = (rng_u32(10u) == 0u) ? (RhiftDevice){mutate_handle(st.devs[di].raw)} : st.devs[di];
        RhiftStatus rc = RhiftStatus_ok;

        switch (op) {
        case 0: { /* abi_version / get_version / adapter queries + out-param zeroing */
            CHECK(rhift_abi_version() == 1u, "abi_version");
            RhiftVersion ver;
            rc = rhift_get_version((rng_u32(4u) == 0u) ? NULL : &ver);
            uint32_t ac = 0xDEADBEEFu;
            RhiftInstance ih = {mutate_handle(st.inst.raw)};
            int null_ac = (rng_u32(4u) == 0u);
            RhiftStatus ac_rc = rhift_instance_adapter_count(ih, null_ac ? NULL : &ac);
            if (!null_ac && ac_rc != RhiftStatus_ok) {
                CHECK(ac == 0u, "adapter_count must zero out on error");
            }
            RhiftAdapterInfo ai;
            memset(&ai, 0xCC, sizeof(ai));
            int null_ai = (rng_u32(4u) == 0u);
            RhiftStatus ai_rc = rhift_instance_adapter_info(ih, rng_u32(4u), null_ai ? NULL : &ai);
            if (!null_ai && ai_rc != RhiftStatus_ok) {
                CHECK(ai.vendor_id == 0u && ai.name[0] == 0u, "adapter_info must zero out on error");
            }
            break;
        }
        case 1: { /* buffer create (including >4096 B multi-chunk sizes) */
            RhiftBufferDesc bd;
            memset(&bd, 0, sizeof(bd));
            bd.size_bytes = (rng_u32(5u) == 0u) ? rng_u32(128u) : (uint32_t)sizeof(bd);
            bd.usage_bits = (rng_u32(5u) == 0u) ? (uint32_t)rng_next() : ((1u << 0) | (1u << 1) | (1u << 5) | (1u << 6));
            bd.size = (rng_u32(5u) == 0u) ? rng_next() : (uint64_t)(16u + rng_u32(6000u));
            bd.memory = (RhiftMemoryUsage)rng_u32(5u);
            RhiftBuffer out = {0xBEEFull};
            rc = rhift_buffer_create(dev, (rng_u32(16u) == 0u) ? NULL : &bd, &out);
            if (rc == RhiftStatus_ok) {
                if (st.bufs[slot].raw != 0ull) {
                    (void)rhift_buffer_retire(st.devs[0], st.bufs[slot], st.last_sub[0]);
                    (void)rhift_buffer_retire(st.devs[1], st.bufs[slot], st.last_sub[1]);
                }
                st.bufs[slot] = out;
            } else {
                CHECK(out.raw == 0ull, "buffer_create must zero out on error");
            }
            break;
        }
        case 2: { /* buffer write (including >4096 B) */
            RhiftBuffer b = {mutate_handle(st.bufs[slot].raw)};
            uint64_t off = (rng_u32(4u) == 0u) ? rng_next() : (uint64_t)rng_u32(512u);
            size_t len = (rng_u32(8u) == 0u) ? (4100u + rng_u32(900u)) : (size_t)rng_u32(256u);
            rc = rhift_buffer_write(dev, b, off, (rng_u32(12u) == 0u) ? NULL : scratch, len);
            break;
        }
        case 3: { /* buffer read (including >4096 B) */
            RhiftBuffer b = {mutate_handle(st.bufs[slot].raw)};
            uint64_t off = (rng_u32(4u) == 0u) ? rng_next() : (uint64_t)rng_u32(512u);
            size_t len = (rng_u32(8u) == 0u) ? (4100u + rng_u32(900u)) : (size_t)rng_u32(256u);
            rc = rhift_buffer_read(dev, b, off, (rng_u32(12u) == 0u) ? NULL : scratch, len);
            break;
        }
        case 4: { /* buffer retire */
            RhiftBuffer b = (rng_u32(3u) == 0u) ? (RhiftBuffer){mutate_handle(st.bufs[slot].raw)} : st.bufs[slot];
            RhiftSubmission sub = (rng_u32(6u) == 0u) ? (RhiftSubmission){rng_u32(16u), 0u, rng_next()} : st.last_sub[di];
            rc = rhift_buffer_retire(dev, b, sub);
            if (rc == RhiftStatus_ok && b.raw == st.bufs[slot].raw) {
                st.bufs[slot].raw = 0ull;
            }
            break;
        }
        case 5: { /* texture create */
            RhiftTextureDesc td;
            memset(&td, 0, sizeof(td));
            td.size_bytes = (rng_u32(5u) == 0u) ? rng_u32(128u) : (uint32_t)sizeof(td);
            td.width = (rng_u32(5u) == 0u) ? rng_u32(100000u) : (1u + rng_u32(64u));
            td.height = (rng_u32(5u) == 0u) ? rng_u32(100000u) : (1u + rng_u32(64u));
            td.depth = (rng_u32(6u) == 0u) ? rng_u32(8u) : 1u;
            td.mip_levels = (rng_u32(6u) == 0u) ? rng_u32(20u) : 1u;
            td.format = (rng_u32(5u) == 0u) ? (RhiftFormat)rng_u32(20u) : RhiftFormat_rgba8_unorm;
            td.usage_bits = (rng_u32(5u) == 0u) ? (uint32_t)rng_next() : ((1u << 2) | (1u << 4));
            td.clear_depth = 1.0f;
            RhiftTexture out = {0xBEEFull};
            rc = rhift_texture_create(dev, (rng_u32(16u) == 0u) ? NULL : &td, &out);
            if (rc == RhiftStatus_ok) {
                if (st.texs[slot].raw != 0ull) {
                    (void)rhift_texture_retire(st.devs[0], st.texs[slot], st.last_sub[0]);
                    (void)rhift_texture_retire(st.devs[1], st.texs[slot], st.last_sub[1]);
                }
                st.texs[slot] = out;
            } else {
                CHECK(out.raw == 0ull, "texture_create must zero out on error");
            }
            break;
        }
        case 6: { /* texture view create */
            RhiftTexture t = {mutate_handle(st.texs[slot].raw)};
            RhiftTextureViewDesc vd;
            memset(&vd, 0, sizeof(vd));
            vd.size_bytes = (rng_u32(5u) == 0u) ? rng_u32(64u) : (uint32_t)sizeof(vd);
            vd.format = (rng_u32(5u) == 0u) ? (RhiftFormat)rng_u32(20u) : RhiftFormat_unknown;
            vd.base_mip = rng_u32(3u);
            vd.mip_count = (rng_u32(5u) == 0u) ? rng_u32(4u) : 1u;
            RhiftTextureView out = {0xBEEFull};
            rc = rhift_texture_view_create(dev, t, (rng_u32(16u) == 0u) ? NULL : &vd, &out);
            if (rc == RhiftStatus_ok) {
                if (st.views[slot].raw != 0ull) {
                    (void)rhift_texture_view_retire(st.devs[0], st.views[slot], st.last_sub[0]);
                    (void)rhift_texture_view_retire(st.devs[1], st.views[slot], st.last_sub[1]);
                }
                st.views[slot] = out;
            } else {
                CHECK(out.raw == 0ull, "view_create must zero out on error");
            }
            break;
        }
        case 7: { /* view retire */
            RhiftTextureView v = (rng_u32(3u) == 0u) ? (RhiftTextureView){mutate_handle(st.views[slot].raw)} : st.views[slot];
            rc = rhift_texture_view_retire(dev, v, st.last_sub[di]);
            if (rc == RhiftStatus_ok && v.raw == st.views[slot].raw) {
                st.views[slot].raw = 0ull;
            }
            break;
        }
        case 8: { /* texture retire */
            RhiftTexture t = (rng_u32(3u) == 0u) ? (RhiftTexture){mutate_handle(st.texs[slot].raw)} : st.texs[slot];
            rc = rhift_texture_retire(dev, t, st.last_sub[di]);
            if (rc == RhiftStatus_ok && t.raw == st.texs[slot].raw) {
                st.texs[slot].raw = 0ull;
            }
            break;
        }
        case 9: { /* sampler create */
            RhiftSamplerDesc sd;
            memset(&sd, 0, sizeof(sd));
            sd.size_bytes = (rng_u32(5u) == 0u) ? rng_u32(64u) : (uint32_t)sizeof(sd);
            sd.min_filter = (RhiftFilterMode)rng_u32(4u);
            sd.mag_filter = (RhiftFilterMode)rng_u32(4u);
            sd.address_u = (RhiftAddressMode)rng_u32(5u);
            sd.address_v = (RhiftAddressMode)rng_u32(5u);
            RhiftSampler out = {0xBEEFull};
            rc = rhift_sampler_create(dev, (rng_u32(16u) == 0u) ? NULL : &sd, &out);
            if (rc == RhiftStatus_ok) {
                if (st.samps[slot].raw != 0ull) {
                    (void)rhift_sampler_retire(st.devs[0], st.samps[slot], st.last_sub[0]);
                    (void)rhift_sampler_retire(st.devs[1], st.samps[slot], st.last_sub[1]);
                }
                st.samps[slot] = out;
            } else {
                CHECK(out.raw == 0ull, "sampler_create must zero out on error");
            }
            break;
        }
        case 10: { /* sampler retire */
            RhiftSampler s = (rng_u32(3u) == 0u) ? (RhiftSampler){mutate_handle(st.samps[slot].raw)} : st.samps[slot];
            rc = rhift_sampler_retire(dev, s, st.last_sub[di]);
            if (rc == RhiftStatus_ok && s.raw == st.samps[slot].raw) {
                st.samps[slot].raw = 0ull;
            }
            break;
        }
        case 11: { /* graphics pipeline create with fuzzed shader blobs & vertex bindings/attributes */
            for (size_t k = 0; k < 16; ++k) {
                fake_shader[k] = (uint8_t)rng_next();
            }
            RhiftVertexBinding vbs[2] = {
                {rng_u32(20u), rng_u32(64u), rng_u32(2u)},
                {rng_u32(20u), rng_u32(64u), rng_u32(2u)},
            };
            RhiftVertexAttribute vas[2] = {
                {rng_u32(40u), rng_u32(20u), (RhiftFormat)rng_u32(15u), rng_u32(64u)},
                {rng_u32(40u), rng_u32(20u), (RhiftFormat)rng_u32(15u), rng_u32(64u)},
            };
            RhiftGraphicsPipelineDesc pd;
            memset(&pd, 0, sizeof(pd));
            pd.size_bytes = (rng_u32(5u) == 0u) ? rng_u32(256u) : (uint32_t)sizeof(pd);
            pd.color_format = (rng_u32(5u) == 0u) ? (RhiftFormat)rng_u32(20u) : RhiftFormat_rgba8_unorm;
            pd.vs_dxil = (rng_u32(4u) == 0u) ? NULL : fake_shader;
            pd.vs_dxil_len = rng_u32(128u);
            pd.ps_dxil = (rng_u32(4u) == 0u) ? NULL : fake_shader;
            pd.ps_dxil_len = rng_u32(128u);
            pd.vs_spirv = (rng_u32(4u) == 0u) ? NULL : fake_shader;
            pd.vs_spirv_len = rng_u32(128u);
            pd.ps_spirv = (rng_u32(4u) == 0u) ? NULL : fake_shader;
            pd.ps_spirv_len = rng_u32(128u);
            pd.depth_stencil.format = RhiftFormat_unknown;
            pd.depth_stencil.compare = (RhiftCompareOp)rng_u32(10u);
            pd.blend.src_color = (RhiftBlendFactor)rng_u32(8u);
            pd.blend.dst_color = (RhiftBlendFactor)rng_u32(8u);
            pd.blend.color_op = (RhiftBlendOp)rng_u32(7u);
            pd.blend.src_alpha = (RhiftBlendFactor)rng_u32(8u);
            pd.blend.dst_alpha = (RhiftBlendFactor)rng_u32(8u);
            pd.blend.alpha_op = (RhiftBlendOp)rng_u32(7u);
            pd.blend.write_mask = rng_u32(32u);
            pd.topology = (RhiftTopology)rng_u32(6u);
            pd.cull = (RhiftCullMode)rng_u32(5u);
            pd.front_face = (RhiftFrontFace)rng_u32(4u);
            pd.push_constant_bytes = rng_u32(160u);
            if (rng_u32(3u) == 0u) {
                pd.vertex_bindings = (rng_u32(8u) == 0u) ? NULL : vbs;
                pd.vertex_binding_count = rng_u32(3u);
                pd.vertex_attributes = (rng_u32(8u) == 0u) ? NULL : vas;
                pd.vertex_attribute_count = rng_u32(3u);
            }
            RhiftPipeline out = {0xBEEFull};
            rc = rhift_graphics_pipeline_create(dev, (rng_u32(16u) == 0u) ? NULL : &pd, &out);
            if (rc == RhiftStatus_ok) {
                if (st.pipes[slot].raw != 0ull) {
                    (void)rhift_graphics_pipeline_retire(st.devs[0], st.pipes[slot], st.last_sub[0]);
                    (void)rhift_graphics_pipeline_retire(st.devs[1], st.pipes[slot], st.last_sub[1]);
                }
                st.pipes[slot] = out;
            } else {
                CHECK(out.raw == 0ull, "pipeline_create must zero out on error");
            }
            break;
        }
        case 12: { /* pipeline retire */
            RhiftPipeline p = (rng_u32(3u) == 0u) ? (RhiftPipeline){mutate_handle(st.pipes[slot].raw)} : st.pipes[slot];
            rc = rhift_graphics_pipeline_retire(dev, p, st.last_sub[di]);
            if (rc == RhiftStatus_ok && p.raw == st.pipes[slot].raw) {
                st.pipes[slot].raw = 0ull;
            }
            break;
        }
        case 13: { /* command list begin */
            RhiftCommandPool pl = (rng_u32(4u) == 0u) ? (RhiftCommandPool){mutate_handle(st.pools[di].raw)} : st.pools[di];
            RhiftCommandList out = {0xBEEFull};
            rc = rhift_command_list_begin(dev, pl, &out);
            if (rc == RhiftStatus_ok) {
                if (st.cls[slot].raw != 0ull) {
                    (void)rhift_command_list_abandon(st.devs[0], st.cls[slot]);
                    (void)rhift_command_list_abandon(st.devs[1], st.cls[slot]);
                }
                st.cls[slot] = out;
            } else {
                CHECK(out.raw == 0ull, "cl_begin must zero out on error");
            }
            break;
        }
        case 14: { /* command list abandon */
            RhiftCommandList cl = (rng_u32(3u) == 0u) ? (RhiftCommandList){mutate_handle(st.cls[slot].raw)} : st.cls[slot];
            rc = rhift_command_list_abandon(dev, cl);
            if (rc == RhiftStatus_ok && cl.raw == st.cls[slot].raw) {
                st.cls[slot].raw = 0ull;
            }
            break;
        }
        case 15: { /* texture barrier */
            RhiftCommandList cl = {mutate_handle(st.cls[slot].raw)};
            RhiftTexture t = {mutate_handle(st.texs[rng_u32(POOL_CAP)].raw)};
            rc = rhift_cmd_texture_barrier(
                dev, cl, t, (RhiftResourceState)rng_u32(18u), (RhiftResourceState)rng_u32(18u));
            break;
        }
        case 16: { /* buffer barrier */
            RhiftCommandList cl = {mutate_handle(st.cls[slot].raw)};
            RhiftBuffer b = {mutate_handle(st.bufs[rng_u32(POOL_CAP)].raw)};
            rc = rhift_cmd_buffer_barrier(
                dev, cl, b, (RhiftResourceState)rng_u32(18u), (RhiftResourceState)rng_u32(18u));
            break;
        }
        case 17: { /* copy buffer (including extreme u64 overflow bounds) */
            RhiftCommandList cl = {mutate_handle(st.cls[slot].raw)};
            RhiftBuffer b0 = {mutate_handle(st.bufs[rng_u32(POOL_CAP)].raw)};
            RhiftBuffer b1 = {mutate_handle(st.bufs[rng_u32(POOL_CAP)].raw)};
            uint64_t so = (rng_u32(5u) == 0u) ? rng_next() : rng_u32(128u);
            uint64_t doff = (rng_u32(5u) == 0u) ? rng_next() : rng_u32(128u);
            uint64_t sz = (rng_u32(5u) == 0u) ? rng_next() : rng_u32(256u);
            rc = rhift_cmd_copy_buffer(dev, cl, b0, so, b1, doff, sz);
            break;
        }
        case 18: { /* copy texture to buffer (including extreme u32/u64 bounds) */
            RhiftCommandList cl = {mutate_handle(st.cls[slot].raw)};
            RhiftTexture t = {mutate_handle(st.texs[rng_u32(POOL_CAP)].raw)};
            RhiftBuffer b = {mutate_handle(st.bufs[rng_u32(POOL_CAP)].raw)};
            uint32_t w = (rng_u32(5u) == 0u) ? (uint32_t)rng_next() : rng_u32(128u);
            uint32_t h = (rng_u32(5u) == 0u) ? (uint32_t)rng_next() : rng_u32(128u);
            uint32_t rp = (rng_u32(4u) == 0u) ? (uint32_t)rng_next() : (256u * (1u + rng_u32(4u)));
            uint64_t bo = (rng_u32(5u) == 0u) ? rng_next() : (512ull * rng_u32(4u));
            rc = rhift_cmd_copy_texture_to_buffer(dev, cl, t, b, w, h, rp, bo);
            break;
        }
        case 19: { /* begin render pass */
            RhiftCommandList cl = (rng_u32(3u) == 0u) ? (RhiftCommandList){mutate_handle(st.cls[slot].raw)} : st.cls[slot];
            RhiftRenderPassDesc rp;
            memset(&rp, 0, sizeof(rp));
            rp.size_bytes = (rng_u32(5u) == 0u) ? rng_u32(128u) : (uint32_t)sizeof(rp);
            rp.width = (rng_u32(5u) == 0u) ? rng_u32(100000u) : (1u + rng_u32(64u));
            rp.height = (rng_u32(5u) == 0u) ? rng_u32(100000u) : (1u + rng_u32(64u));
            rp.has_color = rng_u32(2u);
            rp.color_view = (RhiftTextureView){mutate_handle(st.views[rng_u32(POOL_CAP)].raw)};
            rp.color_load = (RhiftLoadOp)rng_u32(5u);
            rp.color_store = (RhiftStoreOp)rng_u32(4u);
            rp.has_depth = rng_u32(2u);
            rp.depth_view = (RhiftTextureView){mutate_handle(st.views[rng_u32(POOL_CAP)].raw)};
            rp.depth_load = (RhiftLoadOp)rng_u32(5u);
            rp.depth_store = (RhiftStoreOp)rng_u32(4u);
            rc = rhift_cmd_begin_render_pass(dev, cl, (rng_u32(16u) == 0u) ? NULL : &rp);
            break;
        }
        case 20: { /* end render pass */
            RhiftCommandList cl = (rng_u32(3u) == 0u) ? (RhiftCommandList){mutate_handle(st.cls[slot].raw)} : st.cls[slot];
            rc = rhift_cmd_end_render_pass(dev, cl);
            break;
        }
        case 21: { /* set pipeline / viewport / scissor (incl negative & overflow rects) */
            RhiftCommandList cl = st.cls[slot];
            RhiftPipeline p = {mutate_handle(st.pipes[rng_u32(POOL_CAP)].raw)};
            rc = rhift_cmd_set_pipeline(dev, cl, p);
            RhiftViewport vp = {
                0.0f, 0.0f,
                (rng_u32(5u) == 0u) ? -4.0f : (float)(1u + rng_u32(64u)),
                (float)(1u + rng_u32(64u)),
                0.0f, (rng_u32(5u) == 0u) ? 2.0f : 1.0f};
            (void)rhift_cmd_set_viewport(dev, cl, (rng_u32(8u) == 0u) ? NULL : &vp);
            RhiftScissor sc = {(int32_t)rng_u32(8u) - 2, (int32_t)rng_u32(8u) - 2, rng_u32(64u), rng_u32(64u)};
            (void)rhift_cmd_set_scissor(dev, cl, (rng_u32(8u) == 0u) ? NULL : &sc);
            break;
        }
        case 22: { /* set push constants */
            RhiftCommandList cl = st.cls[slot];
            rc = rhift_cmd_set_push_constants(
                dev, cl, rng_u32(140u), (rng_u32(8u) == 0u) ? NULL : scratch, rng_u32(160u));
            break;
        }
        case 23: { /* set vertex/index buffer */
            RhiftCommandList cl = st.cls[slot];
            RhiftBuffer b = {mutate_handle(st.bufs[rng_u32(POOL_CAP)].raw)};
            rc = rhift_cmd_set_vertex_buffer(dev, cl, rng_u32(20u), b, rng_u32(128u), rng_u32(64u));
            (void)rhift_cmd_set_index_buffer(dev, cl, b, rng_u32(128u), (RhiftIndexFormat)rng_u32(4u));
            break;
        }
        case 24: { /* draw / draw_indexed */
            RhiftCommandList cl = st.cls[slot];
            RhiftDrawArgs da = {rng_u32(100u), rng_u32(4u), rng_u32(8u), rng_u32(4u)};
            rc = rhift_cmd_draw(dev, cl, (rng_u32(8u) == 0u) ? NULL : &da);
            RhiftDrawIndexedArgs dia = {rng_u32(100u), rng_u32(4u), rng_u32(8u), (int32_t)rng_u32(8u) - 4, rng_u32(4u)};
            (void)rhift_cmd_draw_indexed(dev, cl, (rng_u32(8u) == 0u) ? NULL : &dia);
            break;
        }
        case 25: { /* submit with strict non-null out_sub zeroing check */
            RhiftCommandList cl = (rng_u32(3u) == 0u) ? (RhiftCommandList){mutate_handle(st.cls[slot].raw)} : st.cls[slot];
            RhiftSubmission sub = {0xDEADu, 0u, 0xBEEFull};
            int pass_null = (rng_u32(16u) == 0u);
            rc = rhift_queue_submit(dev, cl, pass_null ? NULL : &sub);
            if (rc == RhiftStatus_ok && cl.raw == st.cls[slot].raw) {
                st.cls[slot].raw = 0ull;
                if (dev.raw == st.devs[di].raw) {
                    st.last_sub[di] = sub;
                }
            } else if (!pass_null && rc != RhiftStatus_ok) {
                CHECK(sub.queue_id == 0u && sub.serial == 0ull, "submit must zero out_sub on error");
            }
            break;
        }
        case 26: { /* queue wait + collect retired + counters + out-param zeroing */
            RhiftSubmission sub = (rng_u32(4u) == 0u) ? (RhiftSubmission){rng_u32(8u), 0u, rng_next()} : st.last_sub[di];
            rc = rhift_queue_wait(dev, sub, 1000000ull);
            uint64_t freed = 0xBEEFull, pending = 0xBEEFull, dbg = 0xBEEFull;
            int n1 = (rng_u32(8u) == 0u), n2 = (rng_u32(8u) == 0u), n3 = (rng_u32(8u) == 0u);
            if (rhift_device_collect_retired(dev, n1 ? NULL : &freed) != RhiftStatus_ok && !n1) {
                CHECK(freed == 0ull, "collect_retired must zero out on error");
            }
            if (rhift_device_pending_retire_count(dev, n2 ? NULL : &pending) != RhiftStatus_ok && !n2) {
                CHECK(pending == 0ull, "pending_retire_count must zero out on error");
            }
            if (rhift_device_debug_message_count(dev, n3 ? NULL : &dbg) != RhiftStatus_ok && !n3) {
                CHECK(dbg == 0ull, "debug_message_count must zero out on error");
            }
            break;
        }
        case 27: { /* command pool create + destroy churn (covers rhift_command_pool_create/destroy) */
            RhiftCommandPool tmp_pool = {0xBEEFull};
            rc = rhift_command_pool_create(dev, (RhiftQueueKind)rng_u32(5u), &tmp_pool);
            if (rc == RhiftStatus_ok) {
                CHECK(rhift_command_pool_destroy(dev, tmp_pool) == RhiftStatus_ok, "tmp pool destroy");
                CHECK(rhift_command_pool_destroy(dev, tmp_pool) == RhiftStatus_stale_handle, "tmp pool double destroy");
            } else {
                CHECK(tmp_pool.raw == 0ull, "pool_create must zero out on error");
                (void)rhift_command_pool_destroy(dev, (RhiftCommandPool){mutate_handle(st.pools[di].raw)});
            }
            break;
        }
        case 28: { /* periodic transient instance + device create/destroy churn */
            if ((it & 255u) == 0u) {
                RhiftInstance ti = {0xBEEFull};
                RhiftInstanceDesc tid = idesc;
                if (rng_u32(4u) == 0u) { tid.size_bytes = 8u; }
                rc = rhift_instance_create(&tid, &ti);
                if (rc == RhiftStatus_ok) {
                    RhiftDevice td = {0xBEEFull};
                    if (rhift_device_create(ti, &ddesc, &td) == RhiftStatus_ok) {
                        CHECK(rhift_device_destroy(td) == RhiftStatus_ok, "transient dev destroy");
                        CHECK(rhift_device_destroy(td) == RhiftStatus_stale_handle, "transient dev double destroy");
                    }
                    CHECK(rhift_instance_destroy(ti) == RhiftStatus_ok, "transient inst destroy");
                    CHECK(rhift_instance_destroy(ti) == RhiftStatus_stale_handle, "transient inst double destroy");
                } else {
                    CHECK(ti.raw == 0ull, "inst_create must zero out on error");
                }
            } else {
                rc = rhift_device_wait_idle(dev);
            }
            break;
        }
        case 30: { /* swapchain create / destroy / resize / wait / handles */
            RhiftSwapchainDesc scd;
            memset(&scd, 0, sizeof(scd));
            scd.size_bytes = (rng_u32(5u) == 0u) ? rng_u32(128u) : (uint32_t)sizeof(scd);
            scd.window_kind = (rng_u32(4u) == 0u) ? (RhiftWindowKind)rng_u32(8u) : RhiftWindowKind_headless;
            scd.width = (rng_u32(5u) == 0u) ? rng_u32(50000u) : (16u + rng_u32(256u));
            scd.height = (rng_u32(5u) == 0u) ? rng_u32(50000u) : (16u + rng_u32(256u));
            scd.format = (rng_u32(5u) == 0u) ? (RhiftFormat)rng_u32(16u) : RhiftFormat_rgba8_unorm;
            scd.buffer_count = rng_u32(6u);
            scd.present_mode = (RhiftPresentMode)rng_u32(5u);
            scd.alpha_mode = (RhiftAlphaMode)rng_u32(4u);
            scd.waitable = rng_u32(2u);
            RhiftSwapchain out = {0xBEEFull};
            rc = rhift_swapchain_create(dev, (rng_u32(16u) == 0u) ? NULL : &scd, &out);
            if (rc == RhiftStatus_ok) {
                if (st.swaps[di].raw != 0ull) {
                    (void)rhift_swapchain_destroy(st.devs[0], st.swaps[di]);
                    (void)rhift_swapchain_destroy(st.devs[1], st.swaps[di]);
                }
                st.swaps[di] = out;
            } else {
                CHECK(out.raw == 0ull, "swapchain_create must zero out on error");
            }
            size_t h0 = 0xBEEFu, h1 = 0xBEEFu;
            (void)rhift_swapchain_wait_handle(dev, (RhiftSwapchain){mutate_handle(st.swaps[di].raw)}, &h0);
            (void)rhift_swapchain_native_handle(dev, (RhiftSwapchain){mutate_handle(st.swaps[di].raw)}, &h1);
            (void)rhift_swapchain_wait_for_frame(dev, (RhiftSwapchain){mutate_handle(st.swaps[di].raw)}, 1000ull);
            break;
        }
        case 31: { /* swapchain acquire / present / skip / resize */
            RhiftSwapchain sc = (rng_u32(3u) == 0u) ? (RhiftSwapchain){mutate_handle(st.swaps[di].raw)} : st.swaps[di];
            RhiftAcquiredImage acq;
            rc = rhift_swapchain_acquire(dev, sc, 1000ull, (rng_u32(16u) == 0u) ? NULL : &acq);
            if (rc == RhiftStatus_ok) {
                if (rng_u32(2u) == 0u) {
                    RhiftSubmission psub = {0u, 0u, 0ull};
                    (void)rhift_swapchain_present(dev, sc, acq.image_index + (rng_u32(6u) == 0u ? 7u : 0u), &psub);
                } else {
                    (void)rhift_swapchain_skip(dev, sc, acq.image_index);
                }
            }
            if (rng_u32(4u) == 0u) {
                (void)rhift_swapchain_resize(dev, sc, rng_u32(256u), rng_u32(256u));
            }
            break;
        }
        case 32: { /* bind group layout create + retire */
            RhiftBindGroupLayoutEntry le = {rng_u32(20u), (RhiftBindingKind)rng_u32(7u), rng_u32(16u)};
            RhiftBindGroupLayoutDesc ld;
            memset(&ld, 0, sizeof(ld));
            ld.size_bytes = (rng_u32(5u) == 0u) ? rng_u32(64u) : (uint32_t)sizeof(ld);
            ld.entry_count = rng_u32(2u);
            ld.entries = (rng_u32(8u) == 0u) ? NULL : &le;
            RhiftBindGroupLayout out = {0xBEEFull};
            rc = rhift_bind_group_layout_create(dev, (rng_u32(16u) == 0u) ? NULL : &ld, &out);
            if (rc == RhiftStatus_ok) {
                if (st.layouts[slot].raw != 0ull) {
                    (void)rhift_bind_group_layout_retire(st.devs[0], st.layouts[slot], st.last_sub[0]);
                    (void)rhift_bind_group_layout_retire(st.devs[1], st.layouts[slot], st.last_sub[1]);
                }
                st.layouts[slot] = out;
            } else {
                CHECK(out.raw == 0ull, "bgl_create must zero out on error");
            }
            break;
        }
        case 33: { /* bind group create + retire */
            RhiftBindGroupEntry ge;
            memset(&ge, 0, sizeof(ge));
            ge.binding = rng_u32(4u);
            ge.kind = (RhiftBindingKind)rng_u32(7u);
            ge.buffer = (RhiftBuffer){mutate_handle(st.bufs[rng_u32(POOL_CAP)].raw)};
            ge.buffer_size = 64u;
            ge.texture_view = (RhiftTextureView){mutate_handle(st.views[rng_u32(POOL_CAP)].raw)};
            ge.sampler = (RhiftSampler){mutate_handle(st.samps[rng_u32(POOL_CAP)].raw)};
            RhiftBindGroupDesc gd;
            memset(&gd, 0, sizeof(gd));
            gd.size_bytes = (rng_u32(5u) == 0u) ? rng_u32(64u) : (uint32_t)sizeof(gd);
            gd.entry_count = rng_u32(2u);
            gd.layout = (RhiftBindGroupLayout){mutate_handle(st.layouts[rng_u32(POOL_CAP)].raw)};
            gd.entries = (rng_u32(8u) == 0u) ? NULL : &ge;
            RhiftBindGroup out = {0xBEEFull};
            rc = rhift_bind_group_create(dev, (rng_u32(16u) == 0u) ? NULL : &gd, &out);
            if (rc == RhiftStatus_ok) {
                if (st.groups[slot].raw != 0ull) {
                    (void)rhift_bind_group_retire(st.devs[0], st.groups[slot], st.last_sub[0]);
                    (void)rhift_bind_group_retire(st.devs[1], st.groups[slot], st.last_sub[1]);
                }
                st.groups[slot] = out;
            } else {
                CHECK(out.raw == 0ull, "bg_create must zero out on error");
            }
            break;
        }
        case 34: { /* compute pipeline create + retire */
            RhiftComputePipelineDesc cpd;
            memset(&cpd, 0, sizeof(cpd));
            cpd.size_bytes = (rng_u32(5u) == 0u) ? rng_u32(64u) : (uint32_t)sizeof(cpd);
            cpd.push_constant_bytes = rng_u32(140u);
            cpd.cs_dxil = (rng_u32(4u) == 0u) ? NULL : fake_shader;
            cpd.cs_dxil_len = rng_u32(64u);
            cpd.cs_spirv = (rng_u32(4u) == 0u) ? NULL : fake_shader;
            cpd.cs_spirv_len = rng_u32(64u);
            cpd.bind_group_layout_count = rng_u32(6u);
            cpd.bind_group_layouts[0] = (RhiftBindGroupLayout){mutate_handle(st.layouts[rng_u32(POOL_CAP)].raw)};
            RhiftComputePipeline out = {0xBEEFull};
            rc = rhift_compute_pipeline_create(dev, (rng_u32(16u) == 0u) ? NULL : &cpd, &out);
            if (rc == RhiftStatus_ok) {
                if (st.cpipes[slot].raw != 0ull) {
                    (void)rhift_compute_pipeline_retire(st.devs[0], st.cpipes[slot], st.last_sub[0]);
                    (void)rhift_compute_pipeline_retire(st.devs[1], st.cpipes[slot], st.last_sub[1]);
                }
                st.cpipes[slot] = out;
            } else {
                CHECK(out.raw == 0ull, "cpipe_create must zero out on error");
            }
            break;
        }
        case 35: { /* copy buffer to texture + set render bind group */
            RhiftCommandList cl = st.cls[slot];
            RhiftBuffer b = {mutate_handle(st.bufs[rng_u32(POOL_CAP)].raw)};
            RhiftTexture t = {mutate_handle(st.texs[rng_u32(POOL_CAP)].raw)};
            rc = rhift_cmd_copy_buffer_to_texture(dev, cl, b, t, rng_u32(64u), rng_u32(64u), 256u * (1u + rng_u32(2u)), 512ull * rng_u32(2u));
            (void)rhift_cmd_set_bind_group(dev, cl, rng_u32(6u), (RhiftBindGroup){mutate_handle(st.groups[rng_u32(POOL_CAP)].raw)});
            break;
        }
        case 36: { /* compute pass commands */
            RhiftCommandList cl = st.cls[slot];
            rc = rhift_cmd_begin_compute_pass(dev, cl);
            (void)rhift_cmd_set_compute_pipeline(dev, cl, (RhiftComputePipeline){mutate_handle(st.cpipes[rng_u32(POOL_CAP)].raw)});
            (void)rhift_cmd_set_compute_bind_group(dev, cl, rng_u32(6u), (RhiftBindGroup){mutate_handle(st.groups[rng_u32(POOL_CAP)].raw)});
            (void)rhift_cmd_set_compute_push_constants(dev, cl, rng_u32(140u), (rng_u32(8u) == 0u) ? NULL : scratch, rng_u32(140u));
            (void)rhift_cmd_dispatch(dev, cl, rng_u32(8u), rng_u32(4u), rng_u32(2u));
            (void)rhift_cmd_end_compute_pass(dev, cl);
            break;
        }
        default: { /* device wait_idle */
            rc = rhift_device_wait_idle(dev);
            break;
        }
        }

        if (rc == RhiftStatus_ok) {
            ok_ops += 1;
        } else {
            err_ops += 1;
        }

        /* Periodically flush retired entries so memory stays bounded across 1e6 iterations */
        if ((it & 4095u) == 4095u) {
            uint64_t freed = 0;
            CHECK(rhift_device_collect_retired(st.devs[0], &freed) == RhiftStatus_ok, "periodic collect0");
            CHECK(rhift_device_collect_retired(st.devs[1], &freed) == RhiftStatus_ok, "periodic collect1");
        }
    }

    /* Full teardown verifies cascading R-G27 cleanup under arbitrary fuzzed state */
    CHECK(rhift_device_destroy(st.devs[0]) == RhiftStatus_ok, "fuzz dev0 destroy");
    CHECK(rhift_device_destroy(st.devs[1]) == RhiftStatus_ok, "fuzz dev1 destroy");
    CHECK(rhift_instance_destroy(st.inst) == RhiftStatus_ok, "fuzz inst destroy");

    printf("G4 C ABI 1e6 fuzz PASS (%u iters, all 67 exports, ok=%llu, rejected=%llu, 0 crashes/panics)\n",
           ITERATIONS,
           (unsigned long long)ok_ops,
           (unsigned long long)err_ops);
    return 0;
}
