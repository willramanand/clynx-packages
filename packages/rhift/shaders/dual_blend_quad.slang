// Dual-source blend fullscreen quad shader outputting src0 (SV_Target0) and src1 (SV_Target1 / vk index 1).
struct DualOut {
    [[vk::location(0)]] float4 c0 : SV_Target0;
    [[vk::location(0)]] [[vk::index(1)]] float4 c1 : SV_Target1;
};

[shader("vertex")]
float4 vs_main(uint vid : SV_VertexID) : SV_Position {
    static const float2 positions[6] = {
        float2(-1.0,  1.0),
        float2( 1.0,  1.0),
        float2(-1.0, -1.0),
        float2( 1.0,  1.0),
        float2( 1.0, -1.0),
        float2(-1.0, -1.0),
    };
    return float4(positions[vid], 0.0, 1.0);
}

[shader("fragment")]
DualOut ps_main() {
    DualOut o;
    o.c0 = float4(0.2, 0.4, 0.6, 1.0);
    o.c1 = float4(0.5, 0.25, 0.75, 1.0);
    return o;
}
