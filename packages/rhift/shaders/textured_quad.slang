// Textured quad shader exercising BindGroup 0:
//   binding 0 (space1, b0): uniform buffer (TintUbo)
//   binding 1 (space1, t1): sampled 2D texture
//   binding 2 (space1, s2): sampler state
struct TintUbo {
    float4 tint;
};

[[vk::binding(0, 0)]] ConstantBuffer<TintUbo> ubo : register(b0, space1);
[[vk::binding(1, 0)]] Texture2D<float4> src_tex : register(t1, space1);
[[vk::binding(2, 0)]] SamplerState src_samp : register(s2, space1);

struct VsOut {
    float4 pos : SV_Position;
    float2 uv : TEXCOORD0;
};

[shader("vertex")]
VsOut vs_main(uint vid : SV_VertexID) {
    static const float2 positions[6] = {
        float2(-1.0,  1.0),
        float2( 1.0,  1.0),
        float2(-1.0, -1.0),
        float2( 1.0,  1.0),
        float2( 1.0, -1.0),
        float2(-1.0, -1.0),
    };
    static const float2 uvs[6] = {
        float2(0.0, 0.0),
        float2(1.0, 0.0),
        float2(0.0, 1.0),
        float2(1.0, 0.0),
        float2(1.0, 1.0),
        float2(0.0, 1.0),
    };
    VsOut o;
    o.pos = float4(positions[vid], 0.0, 1.0);
    o.uv = uvs[vid];
    return o;
}

[shader("fragment")]
float4 ps_main(VsOut input) : SV_Target {
    return src_tex.Sample(src_samp, input.uv) * ubo.tint;
}
