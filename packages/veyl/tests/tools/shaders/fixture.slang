// E-RHI R1.1 toolchain fixture (not a production shader; R1.2 migrates quad/subpixel).
// Exercises: per-target PTAH_VERTEX_ID (fix a), instanced float4 attributes packed by
// tools/build-shaders.py, a shared-layout texture slot, and dual-source output (Index-0 patch, fix b).
#ifndef PTAH_VERTEX_ID
#error tools/build-shaders.py defines PTAH_VERTEX_ID per target
#endif

[[vk::binding(0, 0)]] Texture2D<float4> atlas : register(t0, space0);

struct VsOut
{
    float4 position : SV_Position;
    float4 color : COLOR0;
    nointerpolation float4 rect : RECT;
};

[shader("vertex")]
VsOut vs_main(uint index : PTAH_VERTEX_ID,
              [[vk::location(0)]] float4 rect : RECT,
              [[vk::location(1)]] float4 color : COLOR)
{
    float2 unit = float2(float(index & 1u), float(index >> 1u));
    VsOut result;
    result.position = float4(rect.xy + unit * rect.zw, 0.0, 1.0);
    result.color = color;
    result.rect = rect;
    return result;
}

[shader("fragment")]
float4 ps_main(VsOut input) : SV_Target
{
    int2 texel = int2(input.position.xy) & 7;
    return input.color * atlas.Load(int3(texel, 0));
}

struct DualOut
{
    [[vk::location(0)]] [[vk::index(0)]] float4 color : SV_Target0;
    [[vk::location(0)]] [[vk::index(1)]] float4 blend : SV_Target1;
};

[shader("fragment")]
DualOut dual_fs(VsOut input)
{
    DualOut result;
    result.color = input.color;
    result.blend = float4(input.color.aaa, 1.0);
    return result;
}
