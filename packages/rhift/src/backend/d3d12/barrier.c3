// D3D12 barriers (M1 1.9 P): legacy ResourceBarrier (M1-OC5; works on every FL 12_0 device + WARP). Enhanced barriers
// (ID3D12GraphicsCommandList7::Barrier when OPTIONS12.EnhancedBarriersSupported) map the same access + stage bits more
// directly: F. One core batch = at most one ResourceBarrier call. Access bits -> legacy states: 0 = COMMON (resources
// are made there; DEVICE buffers decay back to it); UPLOAD / READBACK buffers keep their fixed heap state (no-op); a
// side that maps to the same state as the other is no transition (UAV -> UAV = a UAV barrier, else nothing).
module rhift::backend::d3d12 @feat(WIN32);
import rhift, rhift::pal, rhift::backend::d3d12::gen;

fn gen::D3D12ResourceStates legacy_state(uint access, uint stages, bool texture) @private
{
	if (!access || access == rhift::ACCESS_BIT_PRESENT) return gen::D3D12_RESOURCE_STATE_COMMON;
	if (access & rhift::ACCESS_BIT_STORAGE_WRITE) return gen::D3D12_RESOURCE_STATE_UNORDERED_ACCESS;
	if (texture && access & rhift::ACCESS_BIT_STORAGE_READ) return gen::D3D12_RESOURCE_STATE_UNORDERED_ACCESS;
	if (access & rhift::ACCESS_BIT_COLOR_ATTACHMENT) return gen::D3D12_RESOURCE_STATE_RENDER_TARGET;
	if (access & rhift::ACCESS_BIT_COPY_DST) return gen::D3D12_RESOURCE_STATE_COPY_DEST;
	gen::D3D12ResourceStates s = gen::D3D12_RESOURCE_STATE_COMMON;
	gen::D3D12ResourceStates shader;
	switch (stages & (rhift::STAGE_VERTEX | rhift::STAGE_FRAGMENT | rhift::STAGE_COMPUTE))
	{
		case rhift::STAGE_FRAGMENT: shader = gen::D3D12_RESOURCE_STATE_PIXEL_SHADER_RESOURCE;
		case rhift::STAGE_VERTEX:
		case rhift::STAGE_COMPUTE:
		case rhift::STAGE_VERTEX | rhift::STAGE_COMPUTE: shader = gen::D3D12_RESOURCE_STATE_NON_PIXEL_SHADER_RESOURCE;
		default: shader = gen::D3D12_RESOURCE_STATE_ALL_SHADER_RESOURCE;
	}
	if (access & (rhift::ACCESS_BIT_VERTEX_INPUT | rhift::ACCESS_BIT_UNIFORM)) s |= gen::D3D12_RESOURCE_STATE_VERTEX_AND_CONSTANT_BUFFER;
	if (access & rhift::ACCESS_BIT_INDEX) s |= gen::D3D12_RESOURCE_STATE_INDEX_BUFFER;
	if (access & (rhift::ACCESS_BIT_SAMPLED | rhift::ACCESS_BIT_STORAGE_READ)) s |= shader;
	if (access & rhift::ACCESS_BIT_INDIRECT) s |= gen::D3D12_RESOURCE_STATE_INDIRECT_ARGUMENT;
	if (access & rhift::ACCESS_BIT_COPY_SRC) s |= gen::D3D12_RESOURCE_STATE_COPY_SOURCE;
	return s;  // HOST_READ alone: COMMON (READBACK buffers are skipped before this)
}

fn int cmd_barrier(void* native, BarrierItem* items, uint count)
{
	NativeList* l = native;
	gen::D3D12ResourceBarrier* out = pal::mem_alloc(l.dev.inst.alloc, (usz)count * gen::D3D12ResourceBarrier::size,
		gen::D3D12ResourceBarrier::alignment) ?? null;
	if (!out) return rhift::STATUS_OUT_OF_MEMORY;
	defer pal::mem_free(l.dev.inst.alloc, out);
	uint n = 0;
	for (uint i = 0; i < count; i++)
	{
		BarrierItem* it = &items[i];
		gen::D3D12ResourceBarrier* b = &out[n];
		pal::mem_set(b, 0, gen::D3D12ResourceBarrier::size);
		b.flags = gen::D3D12_RESOURCE_BARRIER_FLAG_NONE;
		switch (it.kind)
		{
			case rhift::BARRIER_KIND_GLOBAL:
				b.type = gen::D3D12_RESOURCE_BARRIER_TYPE_UAV;  // storage-only (core): all UAV accesses
				b.uav.pResource = null;
				n++;
			default:
				void* resource;
				bool texture = it.kind == rhift::BARRIER_KIND_TEXTURE;
				if (texture)
				{
					resource = ((NativeTexture*)it.native).resource;
				}
				else
				{
					if (it.memory != rhift::MEMORY_DEVICE) continue;  // fixed heap state
					resource = ((NativeBuffer*)it.native).resource;
				}
				gen::D3D12ResourceStates before = legacy_state(it.before, it.stages_before, texture);
				gen::D3D12ResourceStates after = legacy_state(it.after, it.stages_after, texture);
				if (before == after)
				{
					if (before != gen::D3D12_RESOURCE_STATE_UNORDERED_ACCESS) continue;
					b.type = gen::D3D12_RESOURCE_BARRIER_TYPE_UAV;
					b.uav.pResource = resource;
					n++;
					continue;
				}
				b.type = gen::D3D12_RESOURCE_BARRIER_TYPE_TRANSITION;
				b.transition = { .pResource = resource, .subresource = gen::D3D12_RESOURCE_BARRIER_ALL_SUBRESOURCES,
					.stateBefore = before, .stateAfter = after };
				n++;
		}
	}
	if (n)
	{
		((gen::FnID3D12GraphicsCommandList_ResourceBarrier)slot(l.list, gen::ID3D12GRAPHICSCOMMANDLIST_RESOURCEBARRIER))(
			l.list, n, out);
	}
	return rhift::STATUS_OK;
}
