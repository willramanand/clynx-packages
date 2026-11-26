// E-RHI R1.1 negative fixture: `stray` sits at space 0 binding 5, outside the shared layout,
// so tools/build-shaders.py must fail the build (never committed as outputs).
[[vk::binding(0, 0)]] Texture2D<float4> atlas : register(t0, space0);
[[vk::binding(5, 0)]] Texture2D<float4> stray : register(t5, space0);

[shader("fragment")]
float4 ps_main(float4 position : SV_Position) : SV_Target
{
    int3 texel = int3(int2(position.xy) & 7, 0);
    return atlas.Load(texel) * stray.Load(texel);
}
