// Two-pass 3D point-light shadow mapping shader (DXIL sm_6_0 + SPIR-V 1.6 / Vulkan 1.3).
//
// Pass 1 (`shadow_vs`): depth-only pass rendering shadow casters from the light's perspective.
//   Uses push constants (`push.m0..m3`) + `scene.lvp0..lvp3` (binding 0 only).
// Pass 2 (`vs_main` + `ps_main`): Blinn-Phong point-light shading with 3x3 hardware PCF shadows.
//   Uses push constants + UBO (`b0, space1`) + shadow depth texture (`t1, space1`)
//   + comparison sampler (`s2, space1`).

struct LitPush {
    float4 m0;
    float4 m1;
    float4 m2;
    float4 m3;
};

struct SceneUbo {
    float4 vp0;
    float4 vp1;
    float4 vp2;
    float4 vp3;
    float4 lvp0;
    float4 lvp1;
    float4 lvp2;
    float4 lvp3;
    float4 camera_pos;  // xyz = camera world pos, w = 1.0 / shadow_map_size
    float4 light_pos;   // xyz = point light world pos, w = light intensity
    float4 light_color; // rgb = light tint, w = ambient strength
};

[[vk::push_constant]] ConstantBuffer<LitPush> push;
[[vk::binding(0, 0)]] ConstantBuffer<SceneUbo> scene : register(b0, space1);
[[vk::binding(1, 0)]] Texture2D<float> shadow_map : register(t1, space1);
[[vk::binding(2, 0)]] SamplerComparisonState shadow_samp : register(s2, space1);

struct ShadowVsIn {
    [[vk::location(0)]] float3 pos : TEXCOORD0;
};

struct LitVsIn {
    [[vk::location(0)]] float3 pos : TEXCOORD0;
    [[vk::location(1)]] float3 normal : TEXCOORD1;
    [[vk::location(2)]] float4 color : TEXCOORD2;
};

struct LitVsOut {
    float4 clip_pos : SV_Position;
    float3 world_pos : TEXCOORD0;
    float3 world_normal : TEXCOORD1;
    float4 color : COLOR0;
};

float4 mul_mat4(float4 c0, float4 c1, float4 c2, float4 c3, float4 v) {
    return c0 * v.x + c1 * v.y + c2 * v.z + c3 * v.w;
}

float3 mul_mat3(float4 c0, float4 c1, float4 c2, float3 v) {
    return c0.xyz * v.x + c1.xyz * v.y + c2.xyz * v.z;
}

[shader("vertex")]
float4 shadow_vs(ShadowVsIn input) : SV_Position {
    float4 world_pos = mul_mat4(push.m0, push.m1, push.m2, push.m3, float4(input.pos, 1.0));
    return mul_mat4(scene.lvp0, scene.lvp1, scene.lvp2, scene.lvp3, world_pos);
}

[shader("vertex")]
LitVsOut vs_main(LitVsIn input) {
    float4 world_pos = mul_mat4(push.m0, push.m1, push.m2, push.m3, float4(input.pos, 1.0));
    LitVsOut o;
    o.clip_pos = mul_mat4(scene.vp0, scene.vp1, scene.vp2, scene.vp3, world_pos);
    o.world_pos = world_pos.xyz;
    o.world_normal = normalize(mul_mat3(push.m0, push.m1, push.m2, input.normal));
    o.color = input.color;
    return o;
}

[shader("fragment")]
float4 ps_main(LitVsOut input) : SV_Target {
    // Emissive marker geometry (e.g. glowing light bulb mesh) sets alpha < 0.5.
    if (input.color.a < 0.5) {
        return float4(input.color.rgb, 1.0);
    }

    float3 N = normalize(input.world_normal);
    float3 to_light = scene.light_pos.xyz - input.world_pos;
    float dist = length(to_light);
    float3 L = to_light / max(dist, 0.0001);
    float3 V = normalize(scene.camera_pos.xyz - input.world_pos);
    float3 H = normalize(L + V);

    float ndotl = max(dot(N, L), 0.0);
    float spec = pow(max(dot(N, H), 0.0), 48.0) * (ndotl > 0.0 ? 0.45 : 0.0);
    float atten = scene.light_pos.w / (1.0 + 0.08 * dist + 0.025 * dist * dist);

    // Normal-offset shadow lookup in unified Rhift NDC (Y-up, Z in [0, 1]).
    float3 shadow_world = input.world_pos + N * (0.025 + 0.02 * (1.0 - ndotl));
    float4 lclip = mul_mat4(scene.lvp0, scene.lvp1, scene.lvp2, scene.lvp3, float4(shadow_world, 1.0));
    float inv_w = 1.0 / max(lclip.w, 0.0001);
    float3 lndc = lclip.xyz * inv_w;
    float2 suv = float2(lndc.x * 0.5 + 0.5, 0.5 - lndc.y * 0.5);
    float sz = lndc.z - 0.0015;

    float shadow = 1.0;
    if (lclip.w > 0.0 && suv.x >= 0.0 && suv.x <= 1.0 && suv.y >= 0.0 && suv.y <= 1.0 && lndc.z >= 0.0 && lndc.z <= 1.0) {
        float texel = scene.camera_pos.w;
        float sum = 0.0;
        for (int dy = -1; dy <= 1; dy += 1) {
            for (int dx = -1; dx <= 1; dx += 1) {
                float2 off = float2(float(dx) * texel, float(dy) * texel);
                sum += shadow_map.SampleCmpLevelZero(shadow_samp, suv + off, sz);
            }
        }
        shadow = sum * (1.0 / 9.0);
    }

    float3 sky_amb = float3(0.24, 0.29, 0.40);
    float3 ground_amb = float3(0.11, 0.10, 0.12);
    float3 ambient = lerp(ground_amb, sky_amb, N.y * 0.5 + 0.5) * scene.light_color.w * input.color.rgb;
    float3 direct = shadow * atten * scene.light_color.rgb * (input.color.rgb * ndotl + float3(spec, spec, spec));

    float3 col = ambient + direct;
    col = col / (col + float3(1.0, 1.0, 1.0));
    float inv_gamma = 1.0 / 2.2;
    col = pow(max(col, float3(0.0, 0.0, 0.0)), float3(inv_gamma, inv_gamma, inv_gamma));
    return float4(col, 1.0);
}
