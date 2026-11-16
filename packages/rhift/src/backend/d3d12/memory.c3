// D3D12 memory (M1 1.4 P): every resource is one committed allocation (DeviceDesc memory_strategy COMMITTED) on the
// heap type its RhiftMemory names: DEVICE → DEFAULT, UPLOAD → UPLOAD, READBACK → READBACK. Heaps / placed resources /
// the upload ring are F.
module rhift::backend::d3d12 @feat(WIN32);
import rhift, rhift::backend::d3d12::gen;

fn gen::D3D12HeapType heap_type(uint memory) @private
{
	switch (memory)
	{
		case rhift::MEMORY_UPLOAD: return gen::D3D12_HEAP_TYPE_UPLOAD;
		case rhift::MEMORY_READBACK: return gen::D3D12_HEAP_TYPE_READBACK;
		default: return gen::D3D12_HEAP_TYPE_DEFAULT;
	}
}

<*
 CreateCommittedResource on the heap for `memory` in `state` (UPLOAD must be GENERIC_READ, READBACK COPY_DEST).
 `clear` = optimized clear value (render targets only) or null. `*out` = the ID3D12Resource; failure logged (what =
 the object kind) + mapped to a status.
*>
fn int committed_create(NativeDevice* d, uint memory, gen::D3D12ResourceDesc* desc, gen::D3D12ResourceStates state,
	gen::D3D12ClearValue* clear, char[] what, void** out)
{
	*out = null;
	gen::D3D12HeapProperties props = {
		.type = heap_type(memory),
		.cpuPageProperty = gen::D3D12_CPU_PAGE_PROPERTY_UNKNOWN,
		.memoryPoolPreference = gen::D3D12_MEMORY_POOL_UNKNOWN,
		.creationNodeMask = 1,
		.visibleNodeMask = 1,
	};
	int hr = ((gen::FnID3D12Device_CreateCommittedResource)slot(d.device, gen::ID3D12DEVICE_CREATECOMMITTEDRESOURCE))(
		d.device, &props, gen::D3D12_HEAP_FLAG_NONE, desc, state, clear, &gen::iid_ID3D12Resource, out);
	if (!d.info_queue1) drain(d);
	if (hr < 0)
	{
		*out = null;
		if (hr == gen::E_OUTOFMEMORY) return rhift::STATUS_OUT_OF_MEMORY;  // a host-sized request: no ERROR line
		return fail(d.log, what, hr);
	}
	return rhift::STATUS_OK;
}

<*
 Map subresource 0 for the resource's life. UPLOAD: empty read range (CPU never reads); READBACK: whole range.
*>
fn int map_persistent(NativeDevice* d, void* resource, uint memory, void** out)
{
	*out = null;
	gen::D3D12Range none = { 0, 0 };
	int hr = ((gen::FnID3D12Resource_Map)slot(resource, gen::ID3D12RESOURCE_MAP))(
		resource, 0, memory == rhift::MEMORY_UPLOAD ? &none : null, out);
	if (hr < 0)
	{
		*out = null;
		return fail(d.log, "ID3D12Resource::Map", hr);
	}
	return rhift::STATUS_OK;
}

fn void unmap(void* resource, uint memory)
{
	gen::D3D12Range none = { 0, 0 };
	((gen::FnID3D12Resource_Unmap)slot(resource, gen::ID3D12RESOURCE_UNMAP))(
		resource, 0, memory == rhift::MEMORY_READBACK ? &none : null);
}
