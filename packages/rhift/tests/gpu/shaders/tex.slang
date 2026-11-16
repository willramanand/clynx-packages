// M1 1.7b GPU test shaders (textured golden). Layout `tex` = set 0 only: a dynamic-offset uniform buffer (per-channel
// scale), a raw read-only storage buffer (added colour, read at the group entry's offset), a 2D texture and a dynamic
// sampler. Every result is an exact n/255: texel * {0, 1} + m/255, NEAREST at texel centres (golden-proof).
struct Tint { float4 scale; };

[[vk::binding(0, 0)]] ConstantBuffer<Tint> tint : register(b0, space0);
[[vk::binding(1, 0)]] ByteAddressBuffer adds : register(t1, space0);
[[vk::binding(2, 0)]] Texture2D<float4> albedo : register(t2, space0);
[[vk::binding(3, 0)]] SamplerState nearest : register(s3, space0);

struct TexIn {
    float2 position : POSITION;
    float2 uv : TEXCOORD0;
};

struct TexOut {
    float4 position : SV_Position;
    float2 uv : TEXCOORD0;
};

[shader("vertex")]
TexOut vs_tex(TexIn v) {
    TexOut o;
    o.position = float4(v.position, 0.0, 1.0);
    o.uv = v.uv;
    return o;
}

[shader("fragment")]
float4 ps_tex(TexOut i) : SV_Target {
    return albedo.Sample(nearest, i.uv) * tint.scale + asfloat(adds.Load4(0));
}
