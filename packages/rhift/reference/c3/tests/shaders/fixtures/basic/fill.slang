// Fixture: compute entry reading a structured buffer and writing a storage buffer. Layout `compute`.
struct Item { float4 weight; uint count; uint pad0; uint pad1; uint pad2; };  // 32 B on both targets

[[vk::binding(0, 0)]] RWStructuredBuffer<uint> data : register(u0, space0);
[[vk::binding(1, 0)]] StructuredBuffer<Item> items : register(t1, space0);

[shader("compute")]
[numthreads(64, 1, 1)]
void cs_main(uint3 id : SV_DispatchThreadID) {
    data[id.x] = id.x * 2u + items[id.x].count;
}
