// Read-only storage buffer (ByteAddressBuffer SRV / read-only SSBO) in BOTH VS & PS,
// sampling an R8_UNORM glyph-mask atlas texture + exercising `discard;` (SPIR-V DemoteToHelperInvocation).
//   binding 0 (space1, t0): read-only storage buffer (ByteAddressBuffer):
//     bytes  0..15: float4 rect_ndc (x0, y0, x1, y1)   -- read in vertex shader
//     bytes 16..31: float4 color    (r, g, b, a)       -- read in fragment shader
//   binding 1 (space1, t1): Texture2D<float> (R8_UNORM mask atlas)
//   binding 2 (space1, s2): SamplerState
[[vk::binding(0, 0)]] ByteAddressBuffer quad_data : register(t0, space1);
[[vk::binding(1, 0)]] Texture2D<float> mask_tex : register(t1, space1);
[[vk::binding(2, 0)]] SamplerState mask_samp : register(s2, space1);

struct VsOut {
    float4 pos : SV_Position;
    float2 uv : TEXCOORD0;
};

[shader("vertex")]
VsOut vs_main(uint vid : SV_VertexID) {
    float4 rect = asfloat(quad_data.Load4(0));
    static const float2 corners[6] = {
        float2(0.0, 0.0),
        float2(1.0, 0.0),
        float2(0.0, 1.0),
        float2(1.0, 0.0),
        float2(1.0, 1.0),
        float2(0.0, 1.0),
    };
    float2 c = corners[vid];
    float x = lerp(rect.x, rect.z, c.x);
    float y = lerp(rect.y, rect.w, c.y);
    VsOut o;
    o.pos = float4(x, y, 0.0, 1.0);
    o.uv = c;
    return o;
}

[shader("fragment")]
float4 ps_main(VsOut input) : SV_Target {
    float cov = mask_tex.Sample(mask_samp, input.uv);
    if (cov < 0.01) {
        discard;
    }
    float4 col = asfloat(quad_data.Load4(16));
    return float4(col.rgb * cov, col.a);
}
