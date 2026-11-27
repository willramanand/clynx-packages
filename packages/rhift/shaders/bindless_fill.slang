// Bindless compute shader exercising Set 3 unbounded buffer table + Set 0 output storage buffer:
//   push constants (space0, b0): count, src_buf_idx, add_val, pad
//   set 0 binding 0 (space1, u0): RWByteAddressBuffer out_buf
//   set 3 binding 1 (space5, t0): ByteAddressBuffer g_bindless_buffers[]
struct BindlessFillPush {
    uint count;
    uint src_buf_idx;
    uint add_val;
    uint pad;
};

[[vk::push_constant]] ConstantBuffer<BindlessFillPush> push;
[[vk::binding(0, 0)]] RWByteAddressBuffer out_buf : register(u0, space1);
[[vk::binding(1, 3)]] ByteAddressBuffer g_bindless_buffers[] : register(t0, space5);

[shader("compute")]
[numthreads(64, 1, 1)]
void cs_main(uint3 tid : SV_DispatchThreadID) {
    if (tid.x < push.count) {
        uint b_idx = NonUniformResourceIndex(push.src_buf_idx);
        uint byte_off = tid.x * 4;
        uint val = g_bindless_buffers[b_idx].Load(byte_off);
        out_buf.Store(byte_off, val + push.add_val);
    }
}
