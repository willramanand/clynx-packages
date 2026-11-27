// Phase 4 Inline RayQuery Compute Shader (Slang -> DXIL sm_6_5 + SPIR-V 1.6 / Vulkan 1.3).
//   binding 0 (space1, t0): RaytracingAccelerationStructure (scene)
//   binding 1 (space1, u1): RWByteAddressBuffer (out_buf)
[[vk::binding(0, 0)]] RaytracingAccelerationStructure scene : register(t0, space1);
[[vk::binding(1, 0)]] RWByteAddressBuffer out_buf : register(u1, space1);

[shader("compute")]
[numthreads(1, 1, 1)]
void cs_main(uint3 tid : SV_DispatchThreadID) {
    if (tid.x != 0u) {
        return;
    }

    // Ray 0: aims straight at unit triangle in z=0 plane from (0.25, 0.25, -1.0) along +Z -> HIT
    RayDesc ray0;
    ray0.Origin = float3(0.25, 0.25, -1.0);
    ray0.Direction = float3(0.0, 0.0, 1.0);
    ray0.TMin = 0.001;
    ray0.TMax = 100.0;

    RayQuery<RAY_FLAG_FORCE_OPAQUE> q0;
    q0.TraceRayInline(scene, RAY_FLAG_NONE, 0xFFu, ray0);
    q0.Proceed();

    uint hit0 = 0u;
    uint hit0_t_bits = 0u;
    uint inst_id = 0u;
    if (q0.CommittedStatus() == COMMITTED_TRIANGLE_HIT) {
        hit0 = 1u;
        hit0_t_bits = asuint(q0.CommittedRayT());
        inst_id = q0.CommittedInstanceID();
    }

    // Ray 1: aims away from triangle at (10.0, 10.0, -1.0) along +Z -> MISS
    RayDesc ray1;
    ray1.Origin = float3(10.0, 10.0, -1.0);
    ray1.Direction = float3(0.0, 0.0, 1.0);
    ray1.TMin = 0.001;
    ray1.TMax = 100.0;

    RayQuery<RAY_FLAG_FORCE_OPAQUE> q1;
    q1.TraceRayInline(scene, RAY_FLAG_NONE, 0xFFu, ray1);
    q1.Proceed();

    uint hit1 = (q1.CommittedStatus() == COMMITTED_TRIANGLE_HIT) ? 1u : 0u;

    out_buf.Store(0u, hit0);
    out_buf.Store(4u, hit1);
    out_buf.Store(8u, hit0_t_bits);
    out_buf.Store(12u, inst_id);
}
