// W3C Compositing & Blending Level 1 layer composite pass (modes 0..11).
// BindGroup 0 (`space1` on D3D12, set 0 on Vulkan):
//   binding 0 (b0, space1): LayerUniforms (32 B)
//   binding 1 (t1, space1): g_backdrop_tex
//   binding 2 (t2, space1): g_source_tex
//   binding 3 (s3, space1): g_sampler
#include "common.slang"

struct LayerUniforms {
    float4 uv_bounds;
    uint   blend_mode;
    float  opacity;
    float2 pad;
};

[[vk::binding(0, 0)]] ConstantBuffer<LayerUniforms> g_layer : register(b0, space1);
[[vk::binding(1, 0)]] Texture2D<float4> g_backdrop_tex : register(t1, space1);
[[vk::binding(2, 0)]] Texture2D<float4> g_source_tex : register(t2, space1);
[[vk::binding(3, 0)]] SamplerState g_sampler : register(s3, space1);

struct CompVsOut {
    float4 sv_pos : SV_Position;
    float2 uv : TEXCOORD0;
};

[shader("vertex")]
CompVsOut vs_main(uint vertex_id : SV_VertexID) {
    static const float2 CORNERS[6] = {
        float2(0.0, 0.0),
        float2(1.0, 0.0),
        float2(0.0, 1.0),
        float2(1.0, 0.0),
        float2(1.0, 1.0),
        float2(0.0, 1.0),
    };
    float2 corner = CORNERS[vertex_id % 6u];
    float2 uv = lerp(g_layer.uv_bounds.xy, g_layer.uv_bounds.zw, corner);
    float2 ndc = uv * float2(2.0, -2.0) + float2(-1.0, 1.0);
    CompVsOut o;
    o.sv_pos = float4(ndc, 0.0, 1.0);
    o.uv = uv;
    return o;
}

float3 blend_soft_light(float3 cb, float3 cs) {
    float3 d = select(cb <= 0.25, ((16.0 * cb - 12.0) * cb + 4.0) * cb, sqrt(max(cb, 0.0)));
    return select(cs <= 0.5,
        cb - (1.0 - 2.0 * cs) * cb * (1.0 - cb),
        cb + (2.0 * cs - 1.0) * (d - cb));
}

float3 apply_w3c_blend(float3 b, float3 s, uint mode) {
    if (mode == 1u) { return b * s; }                                           // multiply
    if (mode == 2u) { return b + s - b * s; }                                   // screen
    if (mode == 3u) { return select(b <= 0.5, 2.0 * b * s, 1.0 - 2.0 * (1.0 - b) * (1.0 - s)); } // overlay
    if (mode == 4u) { return min(b, s); }                                       // darken
    if (mode == 5u) { return max(b, s); }                                       // lighten
    if (mode == 6u) { return select(s >= 1.0, float3(1.0, 1.0, 1.0), min(float3(1.0, 1.0, 1.0), b / max(1.0 - s, 1e-4))); } // color-dodge
    if (mode == 7u) { return select(s <= 0.0, float3(0.0, 0.0, 0.0), 1.0 - min(float3(1.0, 1.0, 1.0), (1.0 - b) / max(s, 1e-4))); } // color-burn
    if (mode == 8u) { return select(s <= 0.5, 2.0 * b * s, 1.0 - 2.0 * (1.0 - b) * (1.0 - s)); } // hard-light
    if (mode == 9u) { return blend_soft_light(b, s); }                          // soft-light
    if (mode == 10u) { return abs(b - s); }                                     // difference
    if (mode == 11u) { return b + s - 2.0 * b * s; }                            // exclusion
    return s;                                                                   // normal (0)
}

[shader("fragment")]
float4 ps_main(CompVsOut inp) : SV_Target0 {
    float4 dst = g_backdrop_tex.Sample(g_sampler, inp.uv);
    float4 src = g_source_tex.Sample(g_sampler, inp.uv) * saturate(g_layer.opacity);

    float3 b = dst.rgb / max(dst.a, 1e-4);
    float3 s = src.rgb / max(src.a, 1e-4);
    float3 blended = apply_w3c_blend(b, s, g_layer.blend_mode);

    float3 out_rgb = (1.0 - dst.a) * src.rgb + (1.0 - src.a) * dst.rgb + dst.a * src.a * blended;
    float out_a = src.a + dst.a * (1.0 - src.a);
    return float4(out_rgb, out_a);
}
