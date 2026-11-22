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

// attr_vs: same transform from a vertex stream (exercises the pipeline's vertex input path). uv is read through a
// sentinel test no stream hits (H.2d: `uv * 0.0` folded away -> location 1 unread -> a Vulkan validation performance
// WARNING per pipeline).
struct AttrIn {
    float2 position : POSITION;
    float2 uv : TEXCOORD0;
};

[shader("vertex")]
float4 vs_attr(AttrIn v) : SV_Position {
    float2 p = v.position * push.scale + push.offset;
    if (v.uv.x < -1.0e30) p += float2(8.0, 8.0);
    return float4(p, 0.0, 1.0);
}

// ids_vs (2.4h B6 golden `base_vertex`): position from the stream (fetched at first_vertex + i), instance i shifted
// right by i * 0.5 NDC, uv.x = the vertex id the shader must see (i, base excluded). An id that includes
// first_vertex throws the vertex off-screen; one that includes first_instance shifts the triangle off-screen.
[shader("vertex")]
float4 vs_ids(AttrIn v, uint vid : RHIFT_VERTEX_ID, uint iid : SV_InstanceID) : SV_Position {
    float2 p = v.position * push.scale + push.offset + float2(float(iid) * 0.5, 0.0);
    if (float(vid) != v.uv.x) p += float2(8.0, 8.0);
    return float4(p, 0.0, 1.0);
}

[shader("fragment")]
float4 ps_main() : SV_Target {
    return push.color;
}
