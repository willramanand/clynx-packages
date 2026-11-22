// Fixture: fullscreen-ish triangle, vertex id via the vertex_id_semantic fix-up define + SV_InstanceID (2.4h B6: both
// lower to id - base on SPIR-V).
// Layout `raster`: set 0 = frame cbuffer (dynamic offset) + albedo texture + static sampler; push constants.
import common;

struct Frame { float4x4 mvp; float4 tint; };
struct Push { float2 offset; uint layer; };

[[vk::binding(0, 0)]] ConstantBuffer<Frame> frame : register(b0, space0);
[[vk::binding(1, 0)]] Texture2D<float4> albedo : register(t1, space0);
[[vk::binding(2, 0)]] SamplerState linear_clamp : register(s2, space0);
[[vk::push_constant]] ConstantBuffer<Push> push : register(b0, space7);

struct VsOut {
    float4 pos : SV_Position;
    float4 color : COLOR0;
    float2 uv : TEXCOORD0;
};

[shader("vertex")]
VsOut vs_main(uint vid : FIXTURE_VERTEX_ID, uint iid : SV_InstanceID) {
    VsOut o;
    float2 p = float2(float(vid & 1u), float(vid >> 1u));
    o.pos = mul(frame.mvp, float4(p * 2.0 - 1.0 + push.offset + float(iid) * 0.25, 0.0, 1.0));
    o.color = corner_color(p);
    o.uv = p;
    return o;
}

[shader("fragment")]
float4 ps_main(VsOut i) : SV_Target {
    return i.color * albedo.Sample(linear_clamp, i.uv) * frame.tint * SCALE;
}
