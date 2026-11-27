// Multi-dim sampling shader exercising Texture2DArray, TextureCube, and Texture3D.
struct ArraySamplePush {
    float4 coord;
    uint mode;
    uint _pad0;
    uint _pad1;
    uint _pad2;
};

[[vk::push_constant]] ConstantBuffer<ArraySamplePush> push;
[[vk::binding(0, 0)]] Texture2DArray<float4> tex_arr : register(t0, space1);
[[vk::binding(1, 0)]] TextureCube<float4> tex_cube : register(t1, space1);
[[vk::binding(2, 0)]] Texture3D<float4> tex_3d : register(t2, space1);
[[vk::binding(3, 0)]] SamplerState samp : register(s3, space1);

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
    if (push.mode == 0u) {
        return tex_arr.Sample(samp, push.coord.xyz);
    }
    if (push.mode == 1u) {
        return tex_cube.Sample(samp, normalize(push.coord.xyz));
    }
    return tex_3d.Sample(samp, push.coord.xyz);
}
