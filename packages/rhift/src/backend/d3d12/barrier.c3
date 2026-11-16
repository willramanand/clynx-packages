// D3D12 barriers (M1 1.9 P): legacy ResourceBarrier (M1-OC5; works on every FL 12_0 device + WARP). Enhanced barriers
// (ID3D12GraphicsCommandList7::Barrier when OPTIONS12.EnhancedBarriersSupported) map the same access + stage bits more
// directly: F. One core batch = at most one ResourceBarrier call. Access bits -> legacy states: 0 = COMMON (resources
// are made there; DEVICE buffers decay back to it); UPLOAD / READBACK buffers keep their fixed heap state (no-op); a
// side that maps to the same state as the other is no transition (UAV -> UAV = a UAV barrier, else nothing).
// DISCARD (2.4e, F18): DiscardResource after the batch when `after` is RENDER_TARGET (aliasing barrier: placed, 1.4F).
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
	// One native barrier + at most one discard per item.
	usz bytes = (usz)count * (gen::D3D12ResourceBarrier::size + uptr::size);
	char* scratch = pal::mem_alloc(l.dev.inst.alloc, bytes, gen::D3D12ResourceBarrier::alignment) ?? null;
	if (!scratch) return rhift::STATUS_OUT_OF_MEMORY;
	defer pal::mem_free(l.dev.inst.alloc, scratch);
	gen::D3D12ResourceBarrier* out = (gen::D3D12ResourceBarrier*)scratch;
	void** discards = (void**)(scratch + (usz)count * gen::D3D12ResourceBarrier::size);
	uint n = 0;
	uint d = 0;
	for (uint i = 0; i < count; i++)
	{
		BarrierItem* it = &items[i];
		switch (it.kind)
		{
			case rhift::BARRIER_KIND_GLOBAL:
				gen::D3D12ResourceBarrier* g = &out[n++];
				pal::mem_set(g, 0, gen::D3D12ResourceBarrier::size);
				g.type = gen::D3D12_RESOURCE_BARRIER_TYPE_UAV;  // storage-only (core): all UAV accesses
				g.uav.pResource = null;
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
				// DISCARD (textures only, core): DiscardResource once the batch put the texture in RENDER_TARGET (the
				// only discardable state here: no depth / storage textures in T0). No aliasing barrier: every resource
				// is committed today and the debug layer refuses one on committed memory; placed resources (1.4F)
				// add the null-before aliasing barrier here.
				if (it.flags & rhift::BARRIER_FLAG_DISCARD && after == gen::D3D12_RESOURCE_STATE_RENDER_TARGET)
				{
					discards[d++] = resource;
				}
				if (before == after)
				{
					if (before != gen::D3D12_RESOURCE_STATE_UNORDERED_ACCESS) continue;
					gen::D3D12ResourceBarrier* u = &out[n++];
					pal::mem_set(u, 0, gen::D3D12ResourceBarrier::size);
					u.type = gen::D3D12_RESOURCE_BARRIER_TYPE_UAV;
					u.uav.pResource = resource;
					continue;
				}
				gen::D3D12ResourceBarrier* b = &out[n++];
				pal::mem_set(b, 0, gen::D3D12ResourceBarrier::size);
				b.type = gen::D3D12_RESOURCE_BARRIER_TYPE_TRANSITION;
				b.transition = { .pResource = resource, .subresource = gen::D3D12_RESOURCE_BARRIER_ALL_SUBRESOURCES,
					.stateBefore = before, .stateAfter = after };
		}
	}
	if (n)
	{
		((gen::FnID3D12GraphicsCommandList_ResourceBarrier)slot(l.list, gen::ID3D12GRAPHICSCOMMANDLIST_RESOURCEBARRIER))(
			l.list, n, out);
	}
	for (uint i = 0; i < d; i++)  // whole resource (T0 barriers cover every subresource)
	{
		((gen::FnID3D12GraphicsCommandList_DiscardResource)slot(l.list, gen::ID3D12GRAPHICSCOMMANDLIST_DISCARDRESOURCE))(
			l.list, discards[i], null);
	}
	return rhift::STATUS_OK;
}
