// G3 vertex-buffered 3D mesh and parity shader (Slang -> DXIL sm_6_0 + SPIR-V 1.6 / Vulkan 1.3).
// Push constants pass a column-major 4x4 MVP matrix as 4 explicit float4 columns (64 bytes,
// 16 DWORDs) so DXIL and SPIR-V perform identical column-vector math `mvp * float4(pos, 1.0)`.
struct MeshPush {
    float4 col0;
    float4 col1;
    float4 col2;
    float4 col3;
};

[[vk::push_constant]] ConstantBuffer<MeshPush> push : register(b0, space0);

struct VsIn {
    [[vk::location(0)]] float3 pos : TEXCOORD0;
    [[vk::location(1)]] float4 color : TEXCOORD1;
};

struct VsOut {
    float4 clip_pos : SV_Position;
    float4 color : COLOR0;
};

[shader("vertex")]
VsOut vs_main(VsIn input) {
    VsOut o;
    o.clip_pos = push.col0 * input.pos.x
               + push.col1 * input.pos.y
               + push.col2 * input.pos.z
               + push.col3;
    o.color = input.color;
    return o;
}

[shader("fragment")]
float4 ps_main(VsOut input) : SV_Target {
    return input.color;
}
