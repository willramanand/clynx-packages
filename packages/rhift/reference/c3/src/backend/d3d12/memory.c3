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
 CreateCommittedResource on the heap for `memory` in `state` (UPLOAD must be GENERIC_READ, READBACK COPY_DEST);
 enhanced-barrier devices create textures with CreateCommittedResource3 in layout COMMON (`state` unused there).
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
	int hr;
	if (d.enhanced && desc.dimension != gen::D3D12_RESOURCE_DIMENSION_BUFFER)
	{
		// H0b enhanced: textures get an initial layout (CreateCommittedResource3). COMMON = what legacy creation gives
		// (state COMMON); the first barrier's before 0 is layout UNDEFINED, valid from any layout. Buffers have no
		// layout: the legacy create stays (enhanced barriers take legacy-created buffers as is).
		gen::D3D12ResourceDesc1 desc1 = {
			.dimension = desc.dimension, .alignment = desc.alignment, .width = desc.width, .height = desc.height,
			.depthOrArraySize = desc.depthOrArraySize, .mipLevels = desc.mipLevels, .format = desc.format,
			.sampleDesc = desc.sampleDesc, .layout = desc.layout, .flags = desc.flags,
		};
		hr = ((gen::FnID3D12Device10_CreateCommittedResource3)slot(d.device10, gen::ID3D12DEVICE10_CREATECOMMITTEDRESOURCE3))(
			d.device10, &props, gen::D3D12_HEAP_FLAG_NONE, &desc1, gen::D3D12_BARRIER_LAYOUT_COMMON, clear, null, 0, null,
			&gen::iid_ID3D12Resource, out);
	}
	else
	{
		hr = ((gen::FnID3D12Device_CreateCommittedResource)slot(d.device, gen::ID3D12DEVICE_CREATECOMMITTEDRESOURCE))(
			d.device, &props, gen::D3D12_HEAP_FLAG_NONE, desc, state, clear, &gen::iid_ID3D12Resource, out);
	}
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
