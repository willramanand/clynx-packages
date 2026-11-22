// Backend dispatch for samplers, bind groups, descriptor budgets and the 1.7b copies (M1 1.7b P): same rules as
// backend.c3 (core validated everything; one static call per backend; natives opaque). Kept apart so the bind work
// and the presentation lanes touch different files.
module rhift;
import rhift::pal, rhift::backend::none, rhift::backend::d3d12, rhift::backend::vulkan;

<*
 Descriptor budget of a just-opened device (RhiftDeviceDesc capacities, defaults applied): D3D12 shader-visible heap
 pair (made once per native device), Vulkan descriptor pool. A failure → the caller closes the device.
*>
fn int backend_device_bind_open(Instance* inst, Slot* device, uint descriptors, uint samplers)
{
	void* native = (void*)(uptr)device.data;
	switch (inst.backend)
	{
		case BACKEND_NONE: return STATUS_OK;
		case BACKEND_D3D12: return d3d12::device_bind_open(native, descriptors, samplers);
		case BACKEND_VULKAN: return vulkan::device_bind_open(native, descriptors, samplers);
		default: return STATUS_INTERNAL;
	}
}

fn int backend_sampler_create(Instance* inst, Slot* device, SamplerDesc* d, void** out)
{
	*out = null;
	void* native = (void*)(uptr)device.data;
	switch (inst.backend)
	{
		case BACKEND_NONE: return STATUS_OK;
		case BACKEND_D3D12: return d3d12::sampler_create(native, d, out);
		case BACKEND_VULKAN: return vulkan::sampler_create(native, d, out);
		default: return STATUS_INTERNAL;
	}
}

fn void backend_sampler_destroy(Instance* inst, void* native)
{
	switch (inst.backend)
	{
		case BACKEND_D3D12: d3d12::sampler_destroy(native);
		case BACKEND_VULKAN: vulkan::sampler_destroy(native);
	}
}

<*
 Backend group for set `s` (library copy) of backend layout `layout`: items[s.binding_count] by host binding index
 (static samplers: native null), dyn_items[dyn_count] = host indices of the dynamic uniform buffers, ascending binding.
*>
fn int backend_group_create(Instance* inst, Slot* device, void* layout, LayoutSet* s, BindItem* items, uint* dyn_items,
	uint dyn_count, void** out)
{
	*out = null;
	void* native = (void*)(uptr)device.data;
	switch (inst.backend)
	{
		case BACKEND_NONE: return STATUS_OK;
		case BACKEND_D3D12: return d3d12::group_create(native, layout, s, items, dyn_items, dyn_count, out);
		case BACKEND_VULKAN: return vulkan::group_create(native, layout, s, items, dyn_items, dyn_count, out);
		default: return STATUS_INTERNAL;
	}
}

fn void backend_group_destroy(Instance* inst, void* native)
{
	switch (inst.backend)
	{
		case BACKEND_D3D12: d3d12::group_destroy(native);
		case BACKEND_VULKAN: vulkan::group_destroy(native);
	}
}

<*
 Bind `group` at set number `set` (host index `set_index` of the pipeline's layout) for the next draws;
 dyn[dyn_count] in ascending binding order.
*>
fn void backend_cmd_bind_group(Instance* inst, void* list, void* pipeline, uint set, uint set_index, void* group,
	uint* dyn, uint dyn_count)
{
	switch (inst.backend)
	{
		case BACKEND_D3D12: d3d12::cmd_bind_group(list, pipeline, set, set_index, group, dyn, dyn_count);
		case BACKEND_VULKAN: vulkan::cmd_bind_group(list, pipeline, set, set_index, group, dyn, dyn_count);
	}
}

fn void backend_cmd_copy_buffer_to_texture(Instance* inst, void* list, void* buffer, ulong offset, uint row_pitch,
	void* texture, uint format, uint mip, Rect2D* rect)
{
	switch (inst.backend)
	{
		case BACKEND_D3D12: d3d12::cmd_copy_buffer_to_texture(list, buffer, offset, row_pitch, texture, format, mip, rect);
		case BACKEND_VULKAN: vulkan::cmd_copy_buffer_to_texture(list, buffer, offset, row_pitch, texture, format, mip, rect);
	}
}

fn void backend_cmd_copy_buffer(Instance* inst, void* list, void* src, ulong src_offset, void* dst, ulong dst_offset,
	ulong size)
{
	switch (inst.backend)
	{
		case BACKEND_D3D12: d3d12::cmd_copy_buffer(list, src, src_offset, dst, dst_offset, size);
		case BACKEND_VULKAN: vulkan::cmd_copy_buffer(list, src, src_offset, dst, dst_offset, size);
	}
}
