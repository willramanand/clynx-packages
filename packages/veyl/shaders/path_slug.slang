// SPDX-License-Identifier: Apache-2.0 OR MIT
// Slug / GPUI #66809 quadratic Bezier winding-number coverage shader.
// Matches CPU reference `eval_curve_winding` & `0x2E74` root eligibility in `src/render/path.cx`.
// BindGroup 0 (`space1` on D3D12, set 0 on Vulkan):
//   binding 0 (b0, space1): FrameUniforms
//   binding 1 (t1, space1): StructuredBuffer<QuadInstance> (read-only SSBO)
//   binding 2 (t2, space1): StructuredBuffer<PaintWord> (read-only SSBO)
#include "common.slang"

[[vk::binding(0, 0)]] ConstantBuffer<FrameUniforms> g_frame : register(b0, space1);
[[vk::binding(1, 0)]] StructuredBuffer<QuadInstance> g_quads : register(t1, space1);
[[vk::binding(2, 0)]] StructuredBuffer<PaintWord> g_paint_words : register(t2, space1);

struct PathVsOut {
    float4 sv_pos : SV_Position;
    float2 px_pos : TEXCOORD0;
    nointerpolation uint tile_idx : TEXCOORD1;
};

[shader("vertex")]
PathVsOut vs_main(uint vertex_id : SV_VertexID, uint instance_id : SV_InstanceID) {
    static const float2 CORNERS[6] = {
        float2(0.0, 0.0),
        float2(1.0, 0.0),
        float2(0.0, 1.0),
        float2(1.0, 0.0),
        float2(1.0, 1.0),
        float2(0.0, 1.0),
    };
    uint qidx = g_frame.first_quad + instance_id;
    QuadInstance q = g_quads[qidx];
    float2 corner = CORNERS[vertex_id % 6u];
    float2 pos = q.rect.xy + corner * q.rect.zw;
    float2 ndc = pos * g_frame.inv_viewport * float2(2.0, -2.0) + float2(-1.0, 1.0);

    PathVsOut o;
    o.sv_pos = float4(ndc, 0.0, 1.0);
    o.px_pos = pos;
    o.tile_idx = qidx;
    return o;
}

float eval_tile_coverage(QuadInstance q, float2 pos) {
    uint curve_count = (q.flags >> 16) & 0xFFFFu;
    bool even_odd = (q.flags & QUAD_FLAG_PATH_EVEN_ODD) != 0u;
    float winding = 0.0;

    for (uint i = 0u; i < curve_count; i++) {
        uint word_idx = q.payload_offset + i * 2u;
        float4 w0 = g_paint_words[word_idx].data;
        float4 w1 = g_paint_words[word_idx + 1u].data;

        float2 p0 = w0.xy - pos;
        float2 p1 = w0.zw - pos;
        float2 p2 = w1.xy - pos;

        uint code = ((p0.y >= 0.0) ? 1u : 0u)
                  | ((p1.y >= 0.0) ? 2u : 0u)
                  | ((p2.y >= 0.0) ? 4u : 0u);
        if (code == 0u || code == 7u) { continue; }

        uint shift = code * 2u;
        bool use_r1 = ((0x2E74u >> shift) & 1u) != 0u;
        bool use_r2 = ((0x2E74u >> (shift + 1u)) & 1u) != 0u;
        if (!use_r1 && !use_r2) { continue; }

        float2 a = p0 - 2.0 * p1 + p2;
        float2 bh = p0 - p1;

        if (abs(a.y) < 1e-5) {
            float denom = p0.y - p2.y;
            if (abs(denom) >= 1e-6) {
                float t = p0.y / denom;
                float xt = (a.x * t - 2.0 * bh.x) * t + p0.x;
                float cov = saturate(xt + 0.5);
                if (use_r1) { winding -= cov; }
                if (use_r2) { winding += cov; }
            }
            continue;
        }

        float disc = bh.y * bh.y - a.y * p0.y;
        if (disc < 0.0) { continue; }
        float d = sqrt(disc);

        if (use_r1) {
            float t1 = (bh.y > 0.0) ? (p0.y / (bh.y + d)) : ((bh.y - d) / a.y);
            float xt1 = (a.x * t1 - 2.0 * bh.x) * t1 + p0.x;
            winding -= saturate(xt1 + 0.5);
        }
        if (use_r2) {
            float t2 = (bh.y < 0.0) ? (p0.y / (bh.y - d)) : ((bh.y + d) / a.y);
            float xt2 = (a.x * t2 - 2.0 * bh.x) * t2 + p0.x;
            winding += saturate(xt2 + 0.5);
        }
    }

    if (even_odd) {
        return saturate(1.0 - abs(fmod(abs(winding), 2.0) - 1.0));
    }
    return saturate(abs(winding));
}

[shader("fragment")]
float4 ps_main(PathVsOut inp) : SV_Target0 {
    QuadInstance q = g_quads[inp.tile_idx];
    float2 clip_d = max(q.clip.xy - inp.px_pos, inp.px_pos - (q.clip.xy + q.clip.zw));
    float clip_mask = saturate(0.5 - max(clip_d.x, clip_d.y));
    if (clip_mask <= 0.0) { discard; }

    float cov = eval_tile_coverage(q, inp.px_pos);
    if (cov <= 0.0) { discard; }

    float group_op = float((q.flags >> 4) & 0xFFu) / 255.0;
    float4 col = unpack_rgba8(q.style.y);
    return float4(col.rgb, col.a * cov * group_op * clip_mask);
}
