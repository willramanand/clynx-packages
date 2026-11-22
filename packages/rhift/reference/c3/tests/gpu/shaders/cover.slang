// H.2f GPU coverage shaders (golden scenes `instanced`, `mrt0` / `mrt1`). Layout `tri` (push constants only, the
// same block as tri.slang). Golden-proof like tri.slang: flat colours (k/255 exact), positions on pixel corners.
struct Push { float4 color; float2 offset; float2 scale; };

[[vk::push_constant]] ConstantBuffer<Push> push : register(b0, space7);

// inst_vs: position per vertex (stream 0); shift + colour per instance (stream 1, per_instance). The colour reaches
// the fragment stage flat (nointerpolation): every pixel of instance i is exactly its colour.
struct InstIn {
    float2 position : POSITION;
    float2 shift : TEXCOORD0;
    float4 color : COLOR0;
};

struct InstOut {
    float4 position : SV_Position;
    nointerpolation float4 color : COLOR0;
};

[shader("vertex")]
InstOut vs_inst(InstIn v) {
    InstOut o;
    o.position = float4(v.position * push.scale + push.offset + v.shift, 0.0, 1.0);
    o.color = v.color;
    return o;
}

[shader("fragment")]
float4 ps_inst(InstOut i) : SV_Target {
    return i.color;
}

// mrt_ps: two colour targets: 0 = the push colour, 1 = its channels rotated (b, r, g, a), exact.
struct MrtOut {
    float4 c0 : SV_Target0;
    float4 c1 : SV_Target1;
};

[shader("fragment")]
MrtOut ps_mrt() {
    MrtOut o;
    o.c0 = push.color;
    o.c1 = float4(push.color.b, push.color.r, push.color.g, push.color.a);
    return o;
}
