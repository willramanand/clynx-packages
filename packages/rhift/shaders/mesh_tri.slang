// Phase 4 Mesh Shader + Pixel Shader (Slang -> DXIL sm_6_5 + SPIR-V 1.6 / Vulkan 1.3).
// Draws a full-screen triangle from a single mesh workgroup using push constant RGBA color.
struct MeshPush {
    float4 color;
};

[[vk::push_constant]] ConstantBuffer<MeshPush> push : register(b0, space0);

struct VertexOut {
    float4 pos : SV_Position;
};

[shader("mesh")]
[outputtopology("triangle")]
[numthreads(1, 1, 1)]
void ms_main(
    uint3 gtid : SV_GroupThreadID,
    OutputVertices<VertexOut, 3> verts,
    OutputIndices<uint3, 1> tris
) {
    SetMeshOutputCounts(3, 1);
    if (gtid.x == 0u) {
        verts[0].pos = float4(-1.0, -1.0, 0.0, 1.0);
        verts[1].pos = float4( 3.0, -1.0, 0.0, 1.0);
        verts[2].pos = float4(-1.0,  3.0, 0.0, 1.0);
        tris[0] = uint3(0u, 1u, 2u);
    }
}

[shader("fragment")]
float4 ps_main() : SV_Target {
    return push.color;
}
