// D3D12 backend stub for non-Windows targets: the same functions as the WIN32 module (instance.c3 / device.c3), so the
// core's dispatch compiles everywhere; RHIFT_BACKEND_D3D12 → UNSUPPORTED at instance_create, nothing else is reachable.
module rhift::backend::d3d12 @feat(POSIX);
import rhift, rhift::pal;

fn int instance_open(pal::Allocator* a, Log* log, uint flags, void** out)
{
	*out = null;
	return rhift::STATUS_UNSUPPORTED;
}

fn void instance_close(void* native) {}

fn uint adapter_count(void* native) => 0;

fn void adapter_info(void* native, uint index, AdapterInfo* out) {}

fn int device_open(void* native_instance, uint adapter_index, void** out)
{
	*out = null;
	return rhift::STATUS_UNSUPPORTED;
}

fn void device_close(void* native) {}

fn void device_caps(void* native, DeviceCaps* out) {}

// Queues (M1 1.2): unreachable here (no instance can open), same names as the WIN32 module (queue.c3).
fn int queue_open(void* native_device, uint type, uint index, void** out)
{
	*out = null;
	return rhift::STATUS_UNSUPPORTED;
}

fn void queue_close(void* native) {}

fn int queue_submit(void* native, uint flags, ulong* serial) => rhift::STATUS_UNSUPPORTED;

fn ulong queue_submitted(void* native) => 0;

fn int queue_completed(void* native, ulong* out) => rhift::STATUS_UNSUPPORTED;

fn int queue_wait(void* native, ulong serial, ulong timeout_ns) => rhift::STATUS_UNSUPPORTED;

fn void queue_flush(void* native) {}

// Resources (M1 1.4 / 1.5): unreachable here, same names as the WIN32 module (resource.c3).
fn int buffer_create(void* native_device, BufferDesc* d, void** out, void** mapped)
{
	*out = null;
	*mapped = null;
	return rhift::STATUS_UNSUPPORTED;
}

fn void buffer_destroy(void* native) {}

fn int texture_create(void* native_device, TextureDesc* d, void** out)
{
	*out = null;
	return rhift::STATUS_UNSUPPORTED;
}

fn void texture_destroy(void* native) {}

fn int view_create(void* native_device, void* texture, uint usage, uint format, uint mip_base, uint mip_count,
	void** out)
{
	*out = null;
	return rhift::STATUS_UNSUPPORTED;
}

fn void view_destroy(void* native) {}

fn int layout_create(void* native_device, PipelineLayoutDesc* d, void** out)
{
	*out = null;
	return rhift::STATUS_UNSUPPORTED;
}

fn void layout_destroy(void* native) {}

fn int pipeline_create(void* native_device, void* layout, GraphicsPipelineDesc* d, void** out)
{
	*out = null;
	return rhift::STATUS_UNSUPPORTED;
}

fn void pipeline_destroy(void* native) {}
