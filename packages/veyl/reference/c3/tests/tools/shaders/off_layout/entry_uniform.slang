// E-RHI R1.1 negative fixture: resources declared as entry-point `uniform` parameters sit under
// entryPoints[].parameters, not globals; tools/build-shaders.py must still fail the shared-layout fit.
[[vk::binding(0, 0)]] Texture2D<float4> atlas : register(t0, space0);

[shader("fragment")]
float4 ps_main(float4 position : SV_Position, uniform Texture2D<float4> sneaky, uniform float4 tint) : SV_Target
{
    int3 texel = int3(int2(position.xy) & 7, 0);
    return atlas.Load(texel) * sneaky.Load(texel) * tint;
}
