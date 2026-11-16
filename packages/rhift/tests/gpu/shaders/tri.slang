// M1 GPU test shaders (1.7 pipelines, 1.8 / 1.11 triangle golden). Golden-proof: no interpolated attributes, the
// colour is flat from push constants, positions are exact binary fractions, so WARP and hardware match bit for bit.
// Layout `tri` = push constants only (32 B on both targets: no DXIL / SPIR-V tail mismatch).
struct Push { float4 color; float2 offset; float2 scale; };

[[vk::push_constant]] ConstantBuffer<Push> push : register(b0, space7);

// tri_vs: vertex id 0..2 -> (-0.5, -0.5), (0.5, -0.5), (0, 0.5) before scale + offset (ids exclude first_vertex
// on both targets since 2.4h B6; any first_vertex draws the same triangle).
[shader("vertex")]
float4 vs_main(uint vid : RHIFT_VERTEX_ID) : SV_Position {
    float2 p = vid == 0u ? float2(-0.5, -0.5) : (vid == 1u ? float2(0.5, -0.5) : float2(0.0, 0.5));
    return float4(p * push.scale + push.offset, 0.0, 1.0);
}

// attr_vs: same transform from a vertex stream (exercises the pipeline's vertex input path).
struct AttrIn {
    float2 position : POSITION;
    float2 uv : TEXCOORD0;
};

[shader("vertex")]
float4 vs_attr(AttrIn v) : SV_Position {
    return float4(v.position * push.scale + push.offset + v.uv * 0.0, 0.0, 1.0);
}

[shader("fragment")]
float4 ps_main() : SV_Target {
    return push.color;
}
