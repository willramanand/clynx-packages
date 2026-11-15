// Fixture: fullscreen-ish triangle, vertex id via the vertex_id_semantic fix-up define.
import common;

struct VsOut {
    float4 pos : SV_Position;
    float4 color : COLOR0;
};

[shader("vertex")]
VsOut vs_main(uint vid : FIXTURE_VERTEX_ID) {
    VsOut o;
    float2 p = float2(float(vid & 1u), float(vid >> 1u));
    o.pos = float4(p * 2.0 - 1.0, 0.0, 1.0);
    o.color = corner_color(p);
    return o;
}

[shader("fragment")]
float4 ps_main(VsOut i) : SV_Target {
    return i.color * SCALE;
}
