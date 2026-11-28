// Depth-only shadow caster vertex shader (DXIL sm_6_0 + SPIR-V 1.6 / Vulkan 1.3).
// Entry point MUST be named `vs_main` to match Rhift's Vulkan pipeline stage creation.

struct LitPush {
    float4 m0;
    float4 m1;
    float4 m2;
    float4 m3;
};

struct ShadowSceneUbo {
    float4 vp0;
    float4 vp1;
    float4 vp2;
    float4 vp3;
    float4 lvp0;
    float4 lvp1;
    float4 lvp2;
    float4 lvp3;
    float4 camera_pos;
    float4 light_pos;
    float4 light_color;
};

[[vk::push_constant]] ConstantBuffer<LitPush> push;
[[vk::binding(0, 0)]] ConstantBuffer<ShadowSceneUbo> scene : register(b0, space1);

struct ShadowVsIn {
    [[vk::location(0)]] float3 pos : TEXCOORD0;
};

float4 mul_mat4(float4 c0, float4 c1, float4 c2, float4 c3, float4 v) {
    return c0 * v.x + c1 * v.y + c2 * v.z + c3 * v.w;
}

[shader("vertex")]
float4 vs_main(ShadowVsIn input) : SV_Position {
    float4 world_pos = mul_mat4(push.m0, push.m1, push.m2, push.m3, float4(input.pos, 1.0));
    return mul_mat4(scene.lvp0, scene.lvp1, scene.lvp2, scene.lvp3, world_pos);
}
