// Compute shader exercising push constants + BindGroup 0:
//   push constants (space0, b0): count, add_val
//   binding 0 (space1, b0): uniform buffer (FillParams: mul_val)
//   binding 1 (space1, u1): raw storage buffer (RWByteAddressBuffer)
struct FillPush {
    uint count;
    uint add_val;
};

struct FillParams {
    uint mul_val;
    uint _pad0;
    uint _pad1;
    uint _pad2;
};

[[vk::push_constant]] ConstantBuffer<FillPush> push;
[[vk::binding(0, 0)]] ConstantBuffer<FillParams> params : register(b0, space1);
[[vk::binding(1, 0)]] RWByteAddressBuffer data_buf : register(u1, space1);

[shader("compute")]
[numthreads(64, 1, 1)]
void cs_main(uint3 tid : SV_DispatchThreadID) {
    if (tid.x < push.count) {
        uint byte_off = tid.x * 4;
        uint cur = data_buf.Load(byte_off);
        data_buf.Store(byte_off, cur * params.mul_val + push.add_val);
    }
}
