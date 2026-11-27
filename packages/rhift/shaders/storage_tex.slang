// Compute shader writing to a RWTexture2D<float4> (BindingKind.storage_texture).
struct StorageTexPush {
    float4 fill;
    uint width;
    uint height;
    uint _pad0;
    uint _pad1;
};

[[vk::push_constant]] ConstantBuffer<StorageTexPush> push;
[[vk::binding(0, 0)]] RWTexture2D<float4> out_tex : register(u0, space1);

[shader("compute")]
[numthreads(8, 8, 1)]
void cs_main(uint3 tid : SV_DispatchThreadID) {
    if (tid.x < push.width && tid.y < push.height) {
        out_tex[tid.xy] = push.fill;
    }
}
