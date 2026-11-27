// MRT fullscreen quad shader outputting 3 color targets (SV_Target0..2).
struct MrtOut {
    float4 rt0 : SV_Target0;
    float4 rt1 : SV_Target1;
    float4 rt2 : SV_Target2;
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
MrtOut ps_main() {
    MrtOut o;
    o.rt0 = float4(0.25, 0.50, 0.75, 1.00);
    o.rt1 = float4(1.50, 0.25, 0.50, 1.00);
    o.rt2 = float4(0.50, 0.25, 0.125, 1.00);
    return o;
}
