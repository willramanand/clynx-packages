// Fixture: compute entry writing a storage buffer.
RWStructuredBuffer<uint> data;

[shader("compute")]
[numthreads(64, 1, 1)]
void cs_main(uint3 id : SV_DispatchThreadID) {
    data[id.x] = id.x * 2u;
}
