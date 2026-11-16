// D3D12 barriers (M1 1.9 P; H0b). Two models, fixed per native device at open (device.c3 pick_barriers); one core
// batch = one native call either way.
// - Enhanced (OPTIONS12.EnhancedBarriersSupported, no LEGACY_BARRIERS flag): ID3D12GraphicsCommandList7::Barrier with
//   up to three groups (global, texture, buffer). Access + stage bits map to D3D12_BARRIER_SYNC / ACCESS; a texture
//   side's single image layout (core rule) to D3D12_BARRIER_LAYOUT; texture `before` 0 = UNDEFINED (contents
//   undefined, valid from any layout). DISCARD = layout before UNDEFINED, plus TEXTURE_BARRIER_FLAG_DISCARD when the
//   after layout is a render target / depth write / UAV one (the discardable layouts).
// - Legacy (M1-OC5; every FL 11_0 device + WARP): ResourceBarrier. Access bits -> legacy states: 0 = COMMON
//   (resources are made there; DEVICE buffers decay back to it); a side that maps to the same state as the other is no
//   transition (UAV -> UAV = a UAV barrier, else nothing). DISCARD (2.4e, F18): DiscardResource after the batch when
//   `after` is RENDER_TARGET (aliasing barrier: placed, 1.4F).
// Both: UPLOAD / READBACK buffers keep their fixed heap state (no-op; host access is ordered by fences).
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
	if (l.list7) return cmd_barrier_enhanced(l, items, count);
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

// ---- enhanced (H0b) ----

const uint SHADER_ACCESS @private = rhift::ACCESS_BIT_UNIFORM | rhift::ACCESS_BIT_SAMPLED |
	rhift::ACCESS_BIT_STORAGE_READ | rhift::ACCESS_BIT_STORAGE_WRITE;

fn gen::D3D12BarrierSync enhanced_sync(uint access, uint stages) @private
{
	gen::D3D12BarrierSync s = gen::D3D12_BARRIER_SYNC_NONE;
	if (access & rhift::ACCESS_BIT_VERTEX_INPUT) s |= gen::D3D12_BARRIER_SYNC_VERTEX_SHADING;
	if (access & rhift::ACCESS_BIT_INDEX) s |= gen::D3D12_BARRIER_SYNC_INDEX_INPUT;
	if (access & SHADER_ACCESS)
	{
		// Stage 0 = every shader stage (legacy: ALL_SHADER_RESOURCE, the same superset).
		uint st = stages & (rhift::STAGE_VERTEX | rhift::STAGE_FRAGMENT | rhift::STAGE_COMPUTE);
		if (!st) s |= gen::D3D12_BARRIER_SYNC_ALL_SHADING;
		if (st & rhift::STAGE_VERTEX) s |= gen::D3D12_BARRIER_SYNC_VERTEX_SHADING;
		if (st & rhift::STAGE_FRAGMENT) s |= gen::D3D12_BARRIER_SYNC_PIXEL_SHADING;
		if (st & rhift::STAGE_COMPUTE) s |= gen::D3D12_BARRIER_SYNC_COMPUTE_SHADING;
	}
	if (access & rhift::ACCESS_BIT_COLOR_ATTACHMENT) s |= gen::D3D12_BARRIER_SYNC_RENDER_TARGET;
	if (access & (rhift::ACCESS_BIT_DEPTH_READ | rhift::ACCESS_BIT_DEPTH_WRITE)) s |= gen::D3D12_BARRIER_SYNC_DEPTH_STENCIL;
	if (access & (rhift::ACCESS_BIT_COPY_SRC | rhift::ACCESS_BIT_COPY_DST)) s |= gen::D3D12_BARRIER_SYNC_COPY;
	if (access & rhift::ACCESS_BIT_INDIRECT) s |= gen::D3D12_BARRIER_SYNC_EXECUTE_INDIRECT;
	return s;  // 0 / PRESENT / HOST_READ: no GPU work to order (NONE)
}

<*
 `sync` NONE -> NO_ACCESS (the API pairs them). Buffer STORAGE_READ alone = SRV read (as legacy); with STORAGE_WRITE
 or on a texture = UAV.
*>
fn gen::D3D12BarrierAccess enhanced_access(uint access, bool texture, gen::D3D12BarrierSync sync) @private
{
	if (sync == gen::D3D12_BARRIER_SYNC_NONE) return gen::D3D12_BARRIER_ACCESS_NO_ACCESS;
	gen::D3D12BarrierAccess a = gen::D3D12_BARRIER_ACCESS_COMMON;
	if (access & rhift::ACCESS_BIT_VERTEX_INPUT) a |= gen::D3D12_BARRIER_ACCESS_VERTEX_BUFFER;
	if (access & rhift::ACCESS_BIT_UNIFORM) a |= gen::D3D12_BARRIER_ACCESS_CONSTANT_BUFFER;
	if (access & rhift::ACCESS_BIT_INDEX) a |= gen::D3D12_BARRIER_ACCESS_INDEX_BUFFER;
	if (access & rhift::ACCESS_BIT_SAMPLED) a |= gen::D3D12_BARRIER_ACCESS_SHADER_RESOURCE;
	if (access & rhift::ACCESS_BIT_STORAGE_WRITE) a |= gen::D3D12_BARRIER_ACCESS_UNORDERED_ACCESS;
	if (access & rhift::ACCESS_BIT_STORAGE_READ)
	{
		bool uav = texture || (access & rhift::ACCESS_BIT_STORAGE_WRITE) != 0;
		a |= uav ? gen::D3D12_BARRIER_ACCESS_UNORDERED_ACCESS : gen::D3D12_BARRIER_ACCESS_SHADER_RESOURCE;
	}
	if (access & rhift::ACCESS_BIT_COLOR_ATTACHMENT) a |= gen::D3D12_BARRIER_ACCESS_RENDER_TARGET;
	if (access & rhift::ACCESS_BIT_DEPTH_WRITE) a |= gen::D3D12_BARRIER_ACCESS_DEPTH_STENCIL_WRITE;
	if (access & rhift::ACCESS_BIT_DEPTH_READ) a |= gen::D3D12_BARRIER_ACCESS_DEPTH_STENCIL_READ;
	if (access & rhift::ACCESS_BIT_COPY_SRC) a |= gen::D3D12_BARRIER_ACCESS_COPY_SOURCE;
	if (access & rhift::ACCESS_BIT_COPY_DST) a |= gen::D3D12_BARRIER_ACCESS_COPY_DEST;
	if (access & rhift::ACCESS_BIT_INDIRECT) a |= gen::D3D12_BARRIER_ACCESS_INDIRECT_ARGUMENT;
	return a;
}

<*
 A texture side's image layout (core: one layout per side). 0 = UNDEFINED (before only; after 0 is INVALID_ARG).
*>
fn gen::D3D12BarrierLayout enhanced_layout(uint access) @private
{
	if (!access) return gen::D3D12_BARRIER_LAYOUT_UNDEFINED;
	if (access & (rhift::ACCESS_BIT_STORAGE_READ | rhift::ACCESS_BIT_STORAGE_WRITE)) return gen::D3D12_BARRIER_LAYOUT_UNORDERED_ACCESS;
	if (access & rhift::ACCESS_BIT_COLOR_ATTACHMENT) return gen::D3D12_BARRIER_LAYOUT_RENDER_TARGET;
	if (access & rhift::ACCESS_BIT_DEPTH_WRITE) return gen::D3D12_BARRIER_LAYOUT_DEPTH_STENCIL_WRITE;
	if (access & rhift::ACCESS_BIT_DEPTH_READ) return gen::D3D12_BARRIER_LAYOUT_DEPTH_STENCIL_READ;
	if (access & rhift::ACCESS_BIT_SAMPLED) return gen::D3D12_BARRIER_LAYOUT_SHADER_RESOURCE;
	if (access & rhift::ACCESS_BIT_COPY_SRC) return gen::D3D12_BARRIER_LAYOUT_COPY_SOURCE;
	if (access & rhift::ACCESS_BIT_COPY_DST) return gen::D3D12_BARRIER_LAYOUT_COPY_DEST;
	return gen::D3D12_BARRIER_LAYOUT_PRESENT;  // PRESENT
}

fn int cmd_barrier_enhanced(NativeList* l, BarrierItem* items, uint count) @private
{
	usz tex_bytes = (usz)count * gen::D3D12TextureBarrier::size;
	usz buf_bytes = (usz)count * gen::D3D12BufferBarrier::size;
	usz bytes = tex_bytes + buf_bytes + (usz)count * gen::D3D12GlobalBarrier::size;
	char* scratch = pal::mem_alloc(l.dev.inst.alloc, bytes, gen::D3D12TextureBarrier::alignment) ?? null;
	if (!scratch) return rhift::STATUS_OUT_OF_MEMORY;
	defer pal::mem_free(l.dev.inst.alloc, scratch);
	pal::mem_set(scratch, 0, bytes);
	gen::D3D12TextureBarrier* tex = (gen::D3D12TextureBarrier*)scratch;
	gen::D3D12BufferBarrier* buf = (gen::D3D12BufferBarrier*)(scratch + tex_bytes);
	gen::D3D12GlobalBarrier* glob = (gen::D3D12GlobalBarrier*)(scratch + tex_bytes + buf_bytes);
	uint nt;
	uint nb;
	uint ng;
	for (uint i = 0; i < count; i++)
	{
		BarrierItem* it = &items[i];
		gen::D3D12BarrierSync sb = enhanced_sync(it.before, it.stages_before);
		gen::D3D12BarrierSync sa = enhanced_sync(it.after, it.stages_after);
		switch (it.kind)
		{
			case rhift::BARRIER_KIND_GLOBAL:  // storage-only (core): every UAV access
				gen::D3D12GlobalBarrier* g = &glob[ng++];
				g.syncBefore = sb;
				g.syncAfter = sa;
				g.accessBefore = sb ? gen::D3D12_BARRIER_ACCESS_UNORDERED_ACCESS : gen::D3D12_BARRIER_ACCESS_NO_ACCESS;
				g.accessAfter = sa ? gen::D3D12_BARRIER_ACCESS_UNORDERED_ACCESS : gen::D3D12_BARRIER_ACCESS_NO_ACCESS;
			case rhift::BARRIER_KIND_TEXTURE:
				gen::D3D12TextureBarrier* t = &tex[nt++];
				t.pResource = ((NativeTexture*)it.native).resource;
				t.syncBefore = sb;
				t.syncAfter = sa;
				t.accessBefore = enhanced_access(it.before, true, sb);
				t.accessAfter = enhanced_access(it.after, true, sa);
				t.layoutBefore = enhanced_layout(it.before);
				t.layoutAfter = enhanced_layout(it.after);
				if (it.flags & rhift::BARRIER_FLAG_DISCARD)
				{
					t.layoutBefore = gen::D3D12_BARRIER_LAYOUT_UNDEFINED;
					switch (t.layoutAfter)
					{
						case gen::D3D12_BARRIER_LAYOUT_RENDER_TARGET:
						case gen::D3D12_BARRIER_LAYOUT_DEPTH_STENCIL_WRITE:
						case gen::D3D12_BARRIER_LAYOUT_UNORDERED_ACCESS: t.flags = gen::D3D12_TEXTURE_BARRIER_FLAG_DISCARD;
						default: break;
					}
				}
				if (t.layoutBefore == gen::D3D12_BARRIER_LAYOUT_UNDEFINED) t.accessBefore = gen::D3D12_BARRIER_ACCESS_NO_ACCESS;
				t.subresources = { .indexOrFirstMipLevel = 0xFFFF_FFFF };  // all subresources (T0: whole resource)
			default:
				if (it.memory != rhift::MEMORY_DEVICE) continue;  // fixed heap state
				gen::D3D12BufferBarrier* b = &buf[nb++];
				b.pResource = ((NativeBuffer*)it.native).resource;
				b.syncBefore = sb;
				b.syncAfter = sa;
				b.accessBefore = enhanced_access(it.before, false, sb);
				b.accessAfter = enhanced_access(it.after, false, sa);
				b.size = 0xFFFF_FFFF_FFFF_FFFF;  // whole buffer, offset 0 (the only range D3D12 takes)
		}
	}
	gen::D3D12BarrierGroup[3] groups;
	uint n;
	if (ng) groups[n++] = { .type = gen::D3D12_BARRIER_TYPE_GLOBAL, .numBarriers = ng, .pGlobalBarriers = glob };
	if (nt) groups[n++] = { .type = gen::D3D12_BARRIER_TYPE_TEXTURE, .numBarriers = nt, .pTextureBarriers = tex };
	if (nb) groups[n++] = { .type = gen::D3D12_BARRIER_TYPE_BUFFER, .numBarriers = nb, .pBufferBarriers = buf };
	if (n)
	{
		((gen::FnID3D12GraphicsCommandList7_Barrier)slot(l.list7, gen::ID3D12GRAPHICSCOMMANDLIST7_BARRIER))(
			l.list7, n, &groups);
	}
	return rhift::STATUS_OK;
}
