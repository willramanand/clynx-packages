// SB4 P-dx floor probe shader (test-only). One full-window quad from SV_VertexID,
// no vertex buffer. Compiled offline by the pinned Windows SDK fxc.exe (vs_5_0/ps_5_0)
// by tools/check-floor-probes.ps1; the probe embeds the DXBC headers.
struct VsOut { float4 position : SV_Position; float4 color : COLOR0; };

VsOut vs_main(uint id : SV_VertexID)
{
    // Triangle strip: (0,0) (1,0) (0,1) (1,1) -> inset quad in clip space.
    float2 uv = float2(id & 1, id >> 1);
    VsOut output;
    output.position = float4(uv * 1.5 - 0.75, 0.0, 1.0);
    output.color = float4(0.20, 0.45, 0.85, 1.0);
    return output;
}

float4 ps_main(VsOut input) : SV_Target
{
    return input.color;
}
