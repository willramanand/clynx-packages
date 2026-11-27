// Bindless textured quad shader exercising Set 3 unbounded descriptor tables:
//   push constants (space0, b0): tex_idx, samp_idx, buf_idx, pad
//   set 3 binding 0 (space4, t0): Texture2D<float4> g_bindless_textures[]
//   set 3 binding 1 (space5, t0): ByteAddressBuffer g_bindless_buffers[]
//   set 3 binding 2 (space4, s0): SamplerState g_bindless_samplers[]
struct BindlessQuadPush {
    uint tex_idx;
    uint samp_idx;
    uint buf_idx;
    uint pad;
};

[[vk::push_constant]] ConstantBuffer<BindlessQuadPush> push;
[[vk::binding(0, 3)]] Texture2D<float4> g_bindless_textures[] : register(t0, space4);
[[vk::binding(1, 3)]] ByteAddressBuffer g_bindless_buffers[] : register(t0, space5);
[[vk::binding(2, 3)]] SamplerState g_bindless_samplers[] : register(s0, space4);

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
    uint t_idx = NonUniformResourceIndex(push.tex_idx);
    uint s_idx = NonUniformResourceIndex(push.samp_idx);
    uint b_idx = NonUniformResourceIndex(push.buf_idx);
    float4 tex_c = g_bindless_textures[t_idx].Sample(g_bindless_samplers[s_idx], input.uv);
    float4 buf_c = asfloat(g_bindless_buffers[b_idx].Load4(0));
    return tex_c * buf_c;
}
