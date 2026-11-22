// Backend dispatch: core validation done, one static call per backend (Principle 7: no fn-pointer table). Every backend
// module exports the same set: instance_open / instance_close, adapter_count / adapter_info, device_open /
// device_close / device_caps. Native objects stay opaque here (void*): the instance's in Instance.native, a device's
// in its slot's `data`. rhift::backend::d3d12 is the WIN32 module or its POSIX stub (same functions → UNSUPPORTED);
// rhift::backend::vulkan builds on every OS (loader opened at instance_open).
module rhift;
import rhift::pal, rhift::core::handle, rhift::backend::none, rhift::backend::d3d12, rhift::backend::vulkan;

fn int backend_instance_open(uint backend, pal::Allocator* a, Log* log, uint flags, void** out)
{
	*out = null;
	switch (backend)
	{
		case BACKEND_NONE: return none::instance_open(a, log, flags, out);
		case BACKEND_D3D12: return d3d12::instance_open(a, log, flags, out);
		case BACKEND_VULKAN: return vulkan::instance_open(a, log, flags, out);
		default: return STATUS_UNSUPPORTED;
	}
}

fn void backend_instance_close(Instance* inst)
{
	switch (inst.backend)
	{
		case BACKEND_NONE: none::instance_close(inst.native);
		case BACKEND_D3D12: d3d12::instance_close(inst.native);
		case BACKEND_VULKAN: vulkan::instance_close(inst.native);
	}
	inst.native = null;
}

fn uint backend_adapter_count(Instance* inst)
{
	switch (inst.backend)
	{
		case BACKEND_NONE: return none::adapter_count(inst.native);
		case BACKEND_D3D12: return d3d12::adapter_count(inst.native);
		case BACKEND_VULKAN: return vulkan::adapter_count(inst.native);
		default: return 0;
	}
}

<*
 Fill `out` (every known field; `size` untouched) for `index` < backend_adapter_count.
*>
fn void backend_adapter_info(Instance* inst, uint index, AdapterInfo* out)
{
	switch (inst.backend)
	{
		case BACKEND_NONE: none::adapter_info(inst.native, index, out);
		case BACKEND_D3D12: d3d12::adapter_info(inst.native, index, out);
		case BACKEND_VULKAN: vulkan::adapter_info(inst.native, index, out);
	}
}

<*
 Open (or share, D3D12) the native device for `adapter_index` < backend_adapter_count. `desc` = the validated device
 desc (all fields read, defaults not applied) so per-device choices (features, flags) reach the backend (F8).
*>
fn int backend_device_open(Instance* inst, uint adapter_index, DeviceDesc* desc, void** out)
{
	*out = null;
	switch (inst.backend)
	{
		case BACKEND_NONE: return none::device_open(inst.native, adapter_index, desc, out);
		case BACKEND_D3D12: return d3d12::device_open(inst.native, adapter_index, desc, out);
		case BACKEND_VULKAN: return vulkan::device_open(inst.native, adapter_index, desc, out);
		default: return STATUS_INTERNAL;
	}
}

<*
 Release the native device behind a live device slot (children already released).
*>
fn void backend_device_close(Instance* inst, Slot* device)
{
	void* native = (void*)(uptr)device.data;
	switch (inst.backend)
	{
		case BACKEND_NONE: none::device_close(native);
		case BACKEND_D3D12: d3d12::device_close(native);
		case BACKEND_VULKAN: vulkan::device_close(native);
	}
	device.data = 0;
}

fn void backend_device_caps(Instance* inst, Slot* device, DeviceCaps* out)
{
	void* native = (void*)(uptr)device.data;
	switch (inst.backend)
	{
		case BACKEND_NONE: none::device_caps(native, out);
		case BACKEND_D3D12: d3d12::device_caps(native, out);
		case BACKEND_VULKAN: vulkan::device_caps(native, out);
	}
}

// ---- M1 1.2: queues. `queue` = a TYPE_QUEUE slot (its `data` = the backend queue object); every hook is per queue. ----

fn int backend_queue_open(Instance* inst, Slot* device, uint type, uint index, void** out)
{
	*out = null;
	void* native = (void*)(uptr)device.data;
	switch (inst.backend)
	{
		case BACKEND_NONE: return none::queue_open(&inst.alloc, type, index, out);
		case BACKEND_D3D12: return d3d12::queue_open(native, type, index, out);
		case BACKEND_VULKAN: return vulkan::queue_open(native, type, index, out);
		default: return STATUS_INTERNAL;
	}
}

<*
 Release a backend queue object (not yet waited on: the caller drained it, device_teardown).
*>
fn void backend_queue_close(Instance* inst, void* native)
{
	switch (inst.backend)
	{
		case BACKEND_NONE: none::queue_close(native);
		case BACKEND_D3D12: d3d12::queue_close(native);
		case BACKEND_VULKAN: vulkan::queue_close(native);
	}
}

<*
 Submit with `flags` (SUBMIT_FLAG_*, validated by the core): `*serial` = the queue's next serial on OK.
*>
fn int backend_queue_submit(Instance* inst, Slot* queue, uint flags, ulong* serial)
{
	void* native = (void*)(uptr)queue.data;
	switch (inst.backend)
	{
		case BACKEND_NONE: return none::queue_submit(native, flags, serial);
		case BACKEND_D3D12: return d3d12::queue_submit(native, flags, serial);
		case BACKEND_VULKAN: return vulkan::queue_submit(native, flags, serial);
		default: return STATUS_INTERNAL;
	}
}

fn ulong backend_queue_submitted(Instance* inst, Slot* queue)
{
	void* native = (void*)(uptr)queue.data;
	switch (inst.backend)
	{
		case BACKEND_NONE: return none::queue_submitted(native);
		case BACKEND_D3D12: return d3d12::queue_submitted(native);
		case BACKEND_VULKAN: return vulkan::queue_submitted(native);
		default: return 0;
	}
}

<*
 `*out` = highest completed serial; LOST (out 0) on a removed device.
*>
// `quiet`: a failed query returns its status without an ERROR line (device_drain's poll logs once per drain).
fn int backend_queue_completed(Instance* inst, Slot* queue, ulong* out, bool quiet = false)
{
	void* native = (void*)(uptr)queue.data;
	switch (inst.backend)
	{
		case BACKEND_NONE: return none::queue_completed(native, out, quiet);
		case BACKEND_D3D12: return d3d12::queue_completed(native, out, quiet);
		case BACKEND_VULKAN: return vulkan::queue_completed(native, out, quiet);
		default: return STATUS_INTERNAL;
	}
}

<*
 OK once `serial` (1..submitted, checked by the core) completed; TIMEOUT after `timeout_ns`; LOST on a removed device.
*>
fn int backend_queue_wait(Instance* inst, Slot* queue, ulong serial, ulong timeout_ns)
{
	void* native = (void*)(uptr)queue.data;
	switch (inst.backend)
	{
		case BACKEND_NONE: return none::queue_wait(native, serial, timeout_ns);
		case BACKEND_D3D12: return d3d12::queue_wait(native, serial, timeout_ns);
		case BACKEND_VULKAN: return vulkan::queue_wait(native, serial, timeout_ns);
		default: return STATUS_INTERNAL;
	}
}

<*
 Let held (TEST_HOLD) work complete, so a drain cannot wait on a submission only the host could release.
*>
fn void backend_queue_flush(Instance* inst, Slot* queue)
{
	void* native = (void*)(uptr)queue.data;
	switch (inst.backend)
	{
		case BACKEND_NONE: none::queue_flush(native);
		case BACKEND_D3D12: d3d12::queue_flush(native);
		case BACKEND_VULKAN: vulkan::queue_flush(native);
	}
}

// ---- M1 1.4 / 1.5 + VK-1.5a: resources. Natives opaque (void*); the core objects (resource.c3) hold them. ----

<*
 Create the backend buffer for a validated desc (memory + usage matrix checked by the core). UPLOAD / READBACK:
 `*mapped` = its persistent CPU address.
*>
fn int backend_buffer_create(Instance* inst, Slot* device, BufferDesc* d, void** out, void** mapped)
{
	*out = null;
	*mapped = null;
	void* native = (void*)(uptr)device.data;
	switch (inst.backend)
	{
		case BACKEND_NONE: return none::buffer_create(&inst.alloc, d, out, mapped);
		case BACKEND_D3D12: return d3d12::buffer_create(native, d, out, mapped);
		case BACKEND_VULKAN: return vulkan::buffer_create(native, d, out, mapped);
		default: return STATUS_INTERNAL;
	}
}

fn void backend_buffer_destroy(Instance* inst, void* native)
{
	switch (inst.backend)
	{
		case BACKEND_NONE: none::buffer_destroy(&inst.alloc, native);
		case BACKEND_D3D12: d3d12::buffer_destroy(native);
		case BACKEND_VULKAN: vulkan::buffer_destroy(native);
	}
}

<*
 Create the backend texture for a validated desc (2D, DEVICE memory, depth_or_layers / mip_count / sample_count = 1).
*>
fn int backend_texture_create(Instance* inst, Slot* device, TextureDesc* d, void** out)
{
	*out = null;
	void* native = (void*)(uptr)device.data;
	switch (inst.backend)
	{
		case BACKEND_NONE: return none::texture_create(d, out);
		case BACKEND_D3D12: return d3d12::texture_create(native, d, out);
		case BACKEND_VULKAN: return vulkan::texture_create(native, d, out);
		default: return STATUS_INTERNAL;
	}
}

fn void backend_texture_destroy(Instance* inst, void* native)
{
	switch (inst.backend)
	{
		case BACKEND_NONE: none::texture_destroy(native);
		case BACKEND_D3D12: d3d12::texture_destroy(native);
		case BACKEND_VULKAN: vulkan::texture_destroy(native);
	}
}

<*
 View of `texture` (its backend object; `usage` = the texture's TEXTURE_USAGE_*, SAMPLED and / or COLOR_ATTACHMENT
 set) in `format` (the texture's own in P) over mips [mip_base, mip_base + mip_count) (checked by the core).
*>
fn int backend_view_create(Instance* inst, Slot* device, void* texture, uint usage, uint format, uint mip_base,
	uint mip_count, void** out)
{
	*out = null;
	void* native = (void*)(uptr)device.data;
	switch (inst.backend)
	{
		case BACKEND_NONE: return none::view_create(texture, out);
		case BACKEND_D3D12: return d3d12::view_create(native, texture, usage, format, mip_base, mip_count, out);
		case BACKEND_VULKAN: return vulkan::view_create(native, texture, usage, format, mip_base, mip_count, out);
		default: return STATUS_INTERNAL;
	}
}

fn void backend_view_destroy(Instance* inst, void* native)
{
	switch (inst.backend)
	{
		case BACKEND_NONE: none::view_destroy(native);
		case BACKEND_D3D12: d3d12::view_destroy(native);
		case BACKEND_VULKAN: vulkan::view_destroy(native);
	}
}

// ---- pipeline layouts + graphics pipelines (1.7 P) ----

<*
 Backend layout for a validated library copy (push block NULL = none; sets sorted as the host gave them).
*>
fn int backend_layout_create(Instance* inst, Slot* device, PipelineLayoutDesc* d, void** out)
{
	*out = null;
	void* native = (void*)(uptr)device.data;
	switch (inst.backend)
	{
		case BACKEND_NONE: return none::layout_create(d, out);
		case BACKEND_D3D12: return d3d12::layout_create(native, d, out);
		case BACKEND_VULKAN: return vulkan::layout_create(native, d, out);
		default: return STATUS_INTERNAL;
	}
}

fn void backend_layout_destroy(Instance* inst, void* native)
{
	switch (inst.backend)
	{
		case BACKEND_NONE: none::layout_destroy(native);
		case BACKEND_D3D12: d3d12::layout_destroy(native);
		case BACKEND_VULKAN: vulkan::layout_destroy(native);
	}
}

<*
 Backend graphics pipeline for a validated desc (library copies of streams / attrs / entries / semantics; blob
 container checked for this backend); `layout` = the backend layout object.
*>
fn int backend_pipeline_create(Instance* inst, Slot* device, void* layout, GraphicsPipelineDesc* d, void** out)
{
	*out = null;
	void* native = (void*)(uptr)device.data;
	switch (inst.backend)
	{
		case BACKEND_NONE: return none::pipeline_create(layout, d, out);
		case BACKEND_D3D12: return d3d12::pipeline_create(native, layout, d, out);
		case BACKEND_VULKAN: return vulkan::pipeline_create(native, layout, d, out);
		default: return STATUS_INTERNAL;
	}
}

fn void backend_pipeline_destroy(Instance* inst, void* native)
{
	switch (inst.backend)
	{
		case BACKEND_NONE: none::pipeline_destroy(native);
		case BACKEND_D3D12: d3d12::pipeline_destroy(native);
		case BACKEND_VULKAN: vulkan::pipeline_destroy(native);
	}
}

// ---- command lists + recording (1.8 P) and barriers (1.9 P); Vulkan VK-1.8. Core-validated; natives opaque. ----

<*
 One vertex stream for a draw: backend buffer + byte range from `offset` (`size` bytes) + the pipeline's stride.
*>
struct VertexBinding
{
	void* buffer;
	ulong offset;
	ulong size;
	uint stride;
}

<*
 One validated barrier (core cmd_barrier): RHIFT_BARRIER_KIND_*, flags, the backend resource (GLOBAL: null; BUFFER:
 its memory too), access + stage bits of both sides (T0: whole resource).
*>
struct BarrierItem
{
	uint kind;
	uint flags;
	void* native;
	uint memory;
	uint before;
	uint after;
	uint stages_before;
	uint stages_after;
}

<*
 Can this device make pools for `queue_type` (T0: GRAPHICS)? OK or UNSUPPORTED.
*>
fn int backend_pool_check(Instance* inst, Slot* device, uint queue_type)
{
	switch (inst.backend)
	{
		case BACKEND_NONE: return STATUS_OK;
		case BACKEND_D3D12: return STATUS_OK;
		case BACKEND_VULKAN: return STATUS_OK;
		default: return STATUS_INTERNAL;
	}
}

<*
 A new backend list for `queue_type`, open for recording.
*>
fn int backend_list_create(Instance* inst, Slot* device, uint queue_type, void** out)
{
	*out = null;
	void* native = (void*)(uptr)device.data;
	switch (inst.backend)
	{
		case BACKEND_NONE: return none::list_create(out);
		case BACKEND_D3D12: return d3d12::list_create(native, queue_type, out);
		case BACKEND_VULKAN: return vulkan::list_create(native, queue_type, out);
		default: return STATUS_INTERNAL;
	}
}

<*
 Reopen a list whose last submission completed (or that was never submitted; it may still be open).
*>
fn int backend_list_reset(Instance* inst, void* list)
{
	switch (inst.backend)
	{
		case BACKEND_NONE: return STATUS_OK;
		case BACKEND_D3D12: return d3d12::list_reset(list);
		case BACKEND_VULKAN: return vulkan::list_reset(list);
		default: return STATUS_INTERNAL;
	}
}

fn int backend_list_close(Instance* inst, void* list)
{
	switch (inst.backend)
	{
		case BACKEND_NONE: return STATUS_OK;
		case BACKEND_D3D12: return d3d12::list_close(list);
		case BACKEND_VULKAN: return vulkan::list_close(list);
		default: return STATUS_INTERNAL;
	}
}

fn void backend_list_destroy(Instance* inst, void* list)
{
	switch (inst.backend)
	{
		case BACKEND_NONE: none::list_destroy(list);
		case BACKEND_D3D12: d3d12::list_destroy(list);
		case BACKEND_VULKAN: vulkan::list_destroy(list);
	}
}

<*
 Begin dynamic rendering: `views` = the attachments' backend views (validated), `colors` their load / store ops +
 clear values, `area` inside all of them. Sets viewport + scissor to the area.
*>
fn void backend_cmd_begin_rendering(Instance* inst, void* list, void** views, ColorAttachment* colors, uint count,
	Rect2D* area)
{
	switch (inst.backend)
	{
		case BACKEND_D3D12: d3d12::cmd_begin_rendering(list, views, colors, count, area);
		case BACKEND_VULKAN: vulkan::cmd_begin_rendering(list, views, colors, count, area);
	}
}

fn void backend_cmd_end_rendering(Instance* inst, void* list)
{
	switch (inst.backend)
	{
		case BACKEND_D3D12: d3d12::cmd_end_rendering(list);
		case BACKEND_VULKAN: vulkan::cmd_end_rendering(list);
	}
}

fn void backend_cmd_set_pipeline(Instance* inst, void* list, void* pipeline)
{
	switch (inst.backend)
	{
		case BACKEND_D3D12: d3d12::cmd_set_pipeline(list, pipeline);
		case BACKEND_VULKAN: vulkan::cmd_set_pipeline(list, pipeline);
	}
}

fn void backend_cmd_set_viewport(Instance* inst, void* list, Viewport* v)
{
	switch (inst.backend)
	{
		case BACKEND_D3D12: d3d12::cmd_set_viewport(list, v);
		case BACKEND_VULKAN: vulkan::cmd_set_viewport(list, v);
	}
}

fn void backend_cmd_set_scissor(Instance* inst, void* list, Rect2D* r)
{
	switch (inst.backend)
	{
		case BACKEND_D3D12: d3d12::cmd_set_scissor(list, r);
		case BACKEND_VULKAN: vulkan::cmd_set_scissor(list, r);
	}
}

<*
 `size` bytes (validated against the pipeline's push block) at byte `offset`, read now from `bytes`.
*>
fn void backend_cmd_push_constants(Instance* inst, void* list, void* pipeline, uint offset, uint size, void* bytes)
{
	switch (inst.backend)
	{
		case BACKEND_D3D12: d3d12::cmd_push_constants(list, pipeline, offset, size, bytes);
		case BACKEND_VULKAN: vulkan::cmd_push_constants(list, pipeline, offset, size, bytes);
	}
}

<*
 Draw (counts nonzero, extents validated). `vb_count` > 0: (re)bind streams [0, vb_count) from `vbs` first.
*>
fn void backend_cmd_draw(Instance* inst, void* list, VertexBinding* vbs, uint vb_count, uint vertex_count,
	uint instance_count, uint first_vertex, uint first_instance)
{
	switch (inst.backend)
	{
		case BACKEND_D3D12:
			d3d12::cmd_draw(list, vbs, vb_count, vertex_count, instance_count, first_vertex, first_instance);
		case BACKEND_VULKAN:
			vulkan::cmd_draw(list, vbs, vb_count, vertex_count, instance_count, first_vertex, first_instance);
	}
}

fn void backend_cmd_copy_texture_to_buffer(Instance* inst, void* list, void* texture, uint format, uint mip,
	Rect2D* rect, void* buffer, ulong offset, uint row_pitch)
{
	switch (inst.backend)
	{
		case BACKEND_D3D12: d3d12::cmd_copy_texture_to_buffer(list, texture, format, mip, rect, buffer, offset, row_pitch);
		case BACKEND_VULKAN: vulkan::cmd_copy_texture_to_buffer(list, texture, format, mip, rect, buffer, offset, row_pitch);
	}
}

<*
 One batch of `count` (1 .. MAX_BARRIERS) validated barriers = at most one native call.
*>
fn int backend_cmd_barrier(Instance* inst, void* list, BarrierItem* items, uint count)
{
	switch (inst.backend)
	{
		case BACKEND_NONE: return STATUS_OK;
		case BACKEND_D3D12: return d3d12::cmd_barrier(list, items, count);
		case BACKEND_VULKAN: return vulkan::cmd_barrier(list, items, count);
		default: return STATUS_INTERNAL;
	}
}

<*
 Submit `count` (0 ok) closed backend lists (in order) then signal the next serial, as backend_queue_submit. `lists`
 is the core's scratch: the backend may overwrite it. `swapchains` (`swapchain_count` natives, each holding an
 acquired image, checked): the images this submit writes; Vulkan waits on their acquire semaphores and signals their
 present semaphores in the same batch (D3D12 / NONE: nothing to wire).
*>
fn int backend_queue_submit_lists(Instance* inst, Slot* queue, uint flags, void** lists, uint count, void** swapchains,
	uint swapchain_count, ulong* serial)
{
	void* native = (void*)(uptr)queue.data;
	switch (inst.backend)
	{
		case BACKEND_NONE: return none::queue_submit(native, flags, serial);
		case BACKEND_D3D12: return d3d12::queue_submit_lists(native, flags, lists, count, serial);
		case BACKEND_VULKAN:
			return vulkan::queue_submit_lists(native, flags, lists, count, swapchains, swapchain_count, serial);
		default: return STATUS_INTERNAL;
	}
}

// ---- presentation (M1 1.10 P: D3D12 + NONE; VK-1.10: Vulkan) ----

<*
 Native swapchain for a validated desc on `queue` (a GRAPHICS queue of `device`). `*count` = requested image count
 in, the backend's real count out (Vulkan may make more; D3D12 / NONE keep it).
*>
fn int backend_swapchain_create(Instance* inst, Slot* device, Slot* queue, SwapchainDesc* d, void** out, uint* count)
{
	*out = null;
	switch (inst.backend)
	{
		case BACKEND_NONE: return none::swapchain_create(&inst.alloc, d, out);
		case BACKEND_D3D12: return d3d12::swapchain_create((void*)(uptr)device.data, (void*)(uptr)queue.data, d, out);
		case BACKEND_VULKAN:
			return vulkan::swapchain_create((void*)(uptr)device.data, (void*)(uptr)queue.data, d, out, count);
		default: return STATUS_INTERNAL;
	}
}

<*
 Release the native swapchain (its images' backend textures already gone).
*>
fn void backend_swapchain_destroy(Instance* inst, void* native)
{
	switch (inst.backend)
	{
		case BACKEND_NONE: none::swapchain_destroy(&inst.alloc, native);
		case BACKEND_D3D12: d3d12::swapchain_destroy(native);
		case BACKEND_VULKAN: vulkan::swapchain_destroy(native);
	}
}

<*
 Backend texture (as backend_texture_create makes) wrapping image `index` of the swapchain's current buffers.
*>
fn int backend_swapchain_image(Instance* inst, Slot* device, void* native, uint index, void** out)
{
	*out = null;
	switch (inst.backend)
	{
		case BACKEND_NONE: return none::texture_create(null, out);
		case BACKEND_D3D12: return d3d12::swapchain_image((void*)(uptr)device.data, native, index, out);
		case BACKEND_VULKAN: return vulkan::swapchain_image(native, index, out);
		default: return STATUS_INTERNAL;
	}
}

<*
 `*index` = the image to draw into now. `test`: the last present was occluded -> ask first (NOT_READY = still).
 `wait`: WAITABLE + timeout_ns != 0 -> wait on the frame-latency object first (<= timeout_ns, TIMEOUT), after the
 occlusion test (never take a frame slot and then fail); `*wait_ns` = time spent there. `*suboptimal`: the acquire
 itself said the swapchain no longer matches the surface (Vulkan).
*>
fn int backend_swapchain_acquire(Instance* inst, void* native, bool test, ulong timeout_ns, bool wait, uint* index,
	ulong* wait_ns, bool* suboptimal)
{
	*index = 0;
	*wait_ns = 0;
	*suboptimal = false;
	switch (inst.backend)
	{
		case BACKEND_NONE: return none::swapchain_acquire(native, index);
		case BACKEND_D3D12: return d3d12::swapchain_acquire(native, test, timeout_ns, wait, index, wait_ns);
		case BACKEND_VULKAN: return vulkan::swapchain_acquire(native, test, timeout_ns, index, suboptimal);
		default: return STATUS_INTERNAL;
	}
}

<*
 Queue the present of the acquired image on the swapchain's queue (after its submitted work). OK / NOT_READY
 (occluded) / OUT_OF_DATE / LOST.
*>
fn int backend_swapchain_present(Instance* inst, void* native, Slot* queue, bool* suboptimal)
{
	*suboptimal = false;
	switch (inst.backend)
	{
		case BACKEND_NONE: return none::swapchain_present(native);
		case BACKEND_D3D12: return d3d12::swapchain_present(native, (void*)(uptr)queue.data);
		case BACKEND_VULKAN: return vulkan::swapchain_present(native, suboptimal);
		default: return STATUS_INTERNAL;
	}
}

<*
 Give back the image the last acquire took, never submitted (H.1 A3 / A6): resize / destroy mid-frame, or an acquire
 the core refuses after the backend took it. D3D12: the frame-latency slot the acquire waited for is credited to the
 next acquire; Vulkan: the acquire semaphore's pending signal is consumed by a wait-only submit (the slot's serial
 guards its reuse). The image itself is retired by the resize / destroy that follows.
*>
fn void backend_swapchain_drop(Instance* inst, void* native)
{
	switch (inst.backend)
	{
		case BACKEND_D3D12: d3d12::swapchain_drop(native);
		case BACKEND_VULKAN: vulkan::swapchain_drop(native);
		default: break;
	}
}

<*
 OS wait handle of a WAITABLE swapchain (owned by it). Backends without one -> UNSUPPORTED (M1-OC8).
*>
fn int backend_swapchain_wait_handle(Instance* inst, void* native, ulong* out)
{
	switch (inst.backend)
	{
		case BACKEND_D3D12: return d3d12::swapchain_wait_handle(native, out);
		default: return STATUS_UNSUPPORTED;
	}
}

<*
 New nonzero extent; the images' backend textures are gone and the queue is idle. `*count` as at create.
*>
fn int backend_swapchain_resize(Instance* inst, void* native, uint width, uint height, uint* count)
{
	switch (inst.backend)
	{
		case BACKEND_NONE: return STATUS_OK;
		case BACKEND_D3D12: return d3d12::swapchain_resize(native, width, height);
		case BACKEND_VULKAN: return vulkan::swapchain_resize(native, width, height, count);
		default: return STATUS_INTERNAL;
	}
}
