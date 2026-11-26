// E-RHI R1.1 negative fixture: Texture2DArray / Texture2DMS reflect with baseShape texture2D plus
// array / multisample flags; tools/build-shaders.py must refuse them on plain texture2D slots.
[[vk::binding(0, 0)]] Texture2DArray<float4> atlas : register(t0, space0);
[[vk::binding(1, 0)]] Texture2DMS<float4> images : register(t1, space0);

[shader("fragment")]
float4 ps_main(float4 position : SV_Position) : SV_Target
{
    int2 p = int2(position.xy) & 7;
    return atlas.Load(int4(p, 0, 0)) * images.Load(p, 0);
}
