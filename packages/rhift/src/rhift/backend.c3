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

fn int backend_device_open(Instance* inst, uint adapter_index, void** out)
{
	*out = null;
	switch (inst.backend)
	{
		case BACKEND_NONE: return none::device_open(inst.native, adapter_index, out);
		case BACKEND_D3D12: return d3d12::device_open(inst.native, adapter_index, out);
		case BACKEND_VULKAN: return vulkan::device_open(inst.native, adapter_index, out);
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
fn int backend_queue_completed(Instance* inst, Slot* queue, ulong* out)
{
	void* native = (void*)(uptr)queue.data;
	switch (inst.backend)
	{
		case BACKEND_NONE: return none::queue_completed(native, out);
		case BACKEND_D3D12: return d3d12::queue_completed(native, out);
		case BACKEND_VULKAN: return vulkan::queue_completed(native, out);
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
