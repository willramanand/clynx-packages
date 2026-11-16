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
