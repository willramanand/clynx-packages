// D3D12 stub twins of bindgroup.c3 for non-Windows targets (see stub.c3): unreachable, D3D12 never opens there.
module rhift::backend::d3d12 @feat(POSIX);
import rhift;

fn int device_bind_open(void* native, uint descriptors, uint samplers) => rhift::STATUS_UNSUPPORTED;

fn int sampler_create(void* native_device, SamplerDesc* d, void** out)
{
	*out = null;
	return rhift::STATUS_UNSUPPORTED;
}

fn void sampler_destroy(void* native) {}

fn int group_create(void* native_device, void* layout, LayoutSet* s, BindItem* items, uint* dyn_items, uint dyn_count,
	void** out)
{
	*out = null;
	return rhift::STATUS_UNSUPPORTED;
}

fn void group_destroy(void* native) {}

fn void cmd_bind_group(void* native, void* pipeline, uint set, uint set_index, void* group, uint* dyn, uint dyn_count) {}

fn void cmd_copy_buffer_to_texture(void* native, void* buffer, ulong offset, uint row_pitch, void* texture, uint format,
	uint mip, Rect2D* rect) {}

fn void cmd_copy_buffer(void* native, void* src, ulong src_offset, void* dst, ulong dst_offset, ulong size) {}
