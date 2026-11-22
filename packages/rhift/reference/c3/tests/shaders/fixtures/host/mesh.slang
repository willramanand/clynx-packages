// Fixture (S4 host code): vertex attributes, nested cbuffer struct + array, push constants, struct storage buffer.
struct Light { float4 dir; float4 color; };
struct Scene { float4x4 view_proj; float4 tints[2]; Light sun; uint light_count; float exposure; };
struct Draw { float2 offset; uint material; };
struct Particle { float4 pos; float4 vel; };

[[vk::binding(0, 0)]] ConstantBuffer<Scene> scene : register(b0, space0);
[[vk::binding(1, 0)]] StructuredBuffer<Particle> particles : register(t1, space0);
[[vk::push_constant]] ConstantBuffer<Draw> draw : register(b0, space7);

struct VsIn {
    float3 position : POSITION;
    float3 normal : NORMAL;
    float2 uv : TEXCOORD0;
    uint id : SV_VertexID;
};
struct VsOut { float4 pos : SV_Position; float2 uv : TEXCOORD0; float4 color : COLOR0; };

[shader("vertex")]
VsOut vs_main(VsIn v) {
    VsOut o;
    Particle p = particles[v.id];
    o.pos = mul(scene.view_proj, float4(v.position + p.pos.xyz, 1.0)) + float4(draw.offset, 0, 0);
    o.uv = v.uv;
    o.color = scene.tints[draw.material & 1u] * scene.sun.color * float(scene.light_count) * scene.exposure
        * float4(v.normal, 1.0);
    return o;
}

[shader("fragment")]
float4 ps_main(VsOut i) : SV_Target { return i.color * float4(i.uv, 1, 1); }
