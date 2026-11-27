// Depth-write + comparison shadow-map sampling shader.
// `vs_main` also supports depth-only pipelines (empty PS) when writing depth at Z = push.params.x.
struct ShadowPush {
    float4 params; // x = ndc_z, y = cmp_ref, z = unused, w = unused
};

[[vk::push_constant]] ConstantBuffer<ShadowPush> push;
[[vk::binding(0, 0)]] Texture2D<float> depth_tex : register(t0, space1);
[[vk::binding(1, 0)]] SamplerComparisonState cmp_samp : register(s1, space1);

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
    o.pos = float4(positions[vid], push.params.x, 1.0);
    o.uv = uvs[vid];
    return o;
}

[shader("fragment")]
float4 ps_main(VsOut input) : SV_Target {
    float c = depth_tex.SampleCmpLevelZero(cmp_samp, input.uv, push.params.y);
    return float4(c, c, c, 1.0);
}
