// Dual-filter Kawase backdrop blur upsample + material tint/saturation pass (P3.3).
// BindGroup 0 (`space1` on D3D12, set 0 on Vulkan):
//   binding 0 (b0, space1): BlurUniforms (32 B)
//   binding 1 (t1, space1): g_input_tex
//   binding 2 (s2, space1): g_linear_sampler
#include "common.slang"

struct BlurUniforms {
    float4 tint_rgba;
    float2 texel_size;
    float  offset_px;
    float  saturate_amt;
};

[[vk::binding(0, 0)]] ConstantBuffer<BlurUniforms> g_blur : register(b0, space1);
[[vk::binding(1, 0)]] Texture2D<float4> g_input_tex : register(t1, space1);
[[vk::binding(2, 0)]] SamplerState g_linear_sampler : register(s2, space1);

struct BlurVsOut {
    float4 sv_pos : SV_Position;
    float2 uv : TEXCOORD0;
};

[shader("vertex")]
BlurVsOut vs_main(uint vertex_id : SV_VertexID) {
    float2 uv = float2(float((vertex_id << 1) & 2u), float(vertex_id & 2u));
    float2 ndc = float2(uv.x * 2.0 - 1.0, 1.0 - uv.y * 2.0);
    BlurVsOut o;
    o.sv_pos = float4(ndc, 0.0, 1.0);
    o.uv = uv;
    return o;
}

[shader("fragment")]
float4 ps_main(BlurVsOut inp) : SV_Target0 {
    float2 hp = g_blur.texel_size * g_blur.offset_px;
    float4 sum = float4(0.0, 0.0, 0.0, 0.0);
    sum += g_input_tex.Sample(g_linear_sampler, inp.uv + float2(-hp.x * 2.0, 0.0));
    sum += g_input_tex.Sample(g_linear_sampler, inp.uv + float2( hp.x * 2.0, 0.0));
    sum += g_input_tex.Sample(g_linear_sampler, inp.uv + float2(0.0, -hp.y * 2.0));
    sum += g_input_tex.Sample(g_linear_sampler, inp.uv + float2(0.0,  hp.y * 2.0));
    sum += g_input_tex.Sample(g_linear_sampler, inp.uv + float2(-hp.x, -hp.y)) * 2.0;
    sum += g_input_tex.Sample(g_linear_sampler, inp.uv + float2( hp.x, -hp.y)) * 2.0;
    sum += g_input_tex.Sample(g_linear_sampler, inp.uv + float2(-hp.x,  hp.y)) * 2.0;
    sum += g_input_tex.Sample(g_linear_sampler, inp.uv + float2( hp.x,  hp.y)) * 2.0;
    float4 blurred = sum / 12.0;

    float luma = dot(blurred.rgb, float3(0.2126, 0.7152, 0.0722));
    float3 sat = lerp(float3(luma, luma, luma), blurred.rgb, g_blur.saturate_amt);
    float3 tinted = lerp(sat, g_blur.tint_rgba.rgb, g_blur.tint_rgba.a);
    return float4(tinted, 1.0);
}
