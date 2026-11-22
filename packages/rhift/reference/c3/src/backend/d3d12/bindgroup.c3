// D3D12 samplers + bind groups (M1 1.7b P, M4 F13). One shader-visible CBV / SRV / UAV heap + one shader-visible
// sampler heap per native device (shared by the RhiftDevices on its adapter), sized once at the first device_create
// from RhiftDeviceDesc and released at the last device_close (before the live-object report). A group = one
// contiguous range per heap (first-fit bitmap allocator; callers hold the instance mutex) in the root signature's
// range order: the set's bindings in host order, minus dynamic uniform buffers (root CBVs) and samplers for the
// table, dynamic samplers only for the sampler table (pipeline.c3 builds the same order). Writes: CBV
// (CreateConstantBufferView, size rounded up to 256: UNIFORM buffers are made 256-multiple, resource.c3), read-only
// storage = buffer SRV (raw R32_TYPELESS or structured), texture = CopyDescriptorsSimple from the view's CPU SRV,
// sampler = CreateSampler. Dynamic uniform buffers keep their GPU address; the bind adds the dynamic offset and sets
// the root CBV. Never root SRV / UAV (M3). A list binds the heap pair once (SetDescriptorHeaps) before its first table.
module rhift::backend::d3d12 @feat(WIN32);
import rhift, rhift::pal, rhift::backend::d3d12::gen;

const uint CBV_ALIGN = 256;  // D3D12_CONSTANT_BUFFER_DATA_PLACEMENT_ALIGNMENT: CBV size multiple

struct GpuHeap
{
	void* heap;      // ID3D12DescriptorHeap (shader-visible)
	usz cpu_start;
	ulong gpu_start;
	uint stride;
	uint capacity;
	char* used;      // bitmap, capacity bits
}

struct ShaderHeaps
{
	GpuHeap views;     // CBV / SRV / UAV
	GpuHeap samplers;
	bool warned;       // H0-26 WARNING given (a later device asked more than granted)
}

struct NativeSampler
{
	NativeDevice* dev;
	gen::D3D12SamplerDesc desc;
}

struct NativeGroup
{
	NativeDevice* dev;
	uint table_first;
	uint table_count;
	uint sampler_first;
	uint sampler_count;
	uint dyn_count;
	ulong[rhift::MAX_DYNAMIC_OFFSETS] dyn_va;  // GPU address of each dynamic uniform buffer + its entry offset
}

fn int gpu_heap_open(NativeDevice* d, GpuHeap* h, gen::D3D12DescriptorHeapType type, uint capacity) @private
{
	gen::D3D12DescriptorHeapDesc desc = { .type = type, .numDescriptors = capacity,
		.flags = gen::D3D12_DESCRIPTOR_HEAP_FLAG_SHADER_VISIBLE, .nodeMask = 0 };
	int hr = ((gen::FnID3D12Device_CreateDescriptorHeap)slot(d.device, gen::ID3D12DEVICE_CREATEDESCRIPTORHEAP))(
		d.device, &desc, &gen::iid_ID3D12DescriptorHeap, &h.heap);
	if (hr < 0)
	{
		h.heap = null;
		return fail(d.log, "ID3D12Device::CreateDescriptorHeap (shader-visible)", hr);
	}
	gen::D3D12CpuDescriptorHandle cpu;
	((gen::FnID3D12DescriptorHeap_GetCPUDescriptorHandleForHeapStart)slot(h.heap,
		gen::ID3D12DESCRIPTORHEAP_GETCPUDESCRIPTORHANDLEFORHEAPSTART))(h.heap, &cpu);
	gen::D3D12GpuDescriptorHandle gpu;
	((gen::FnID3D12DescriptorHeap_GetGPUDescriptorHandleForHeapStart)slot(h.heap,
		gen::ID3D12DESCRIPTORHEAP_GETGPUDESCRIPTORHANDLEFORHEAPSTART))(h.heap, &gpu);
	h.cpu_start = cpu.ptr;
	h.gpu_start = gpu.ptr;
	h.stride = ((gen::FnID3D12Device_GetDescriptorHandleIncrementSize)slot(d.device,
		gen::ID3D12DEVICE_GETDESCRIPTORHANDLEINCREMENTSIZE))(d.device, type);
	h.capacity = capacity;
	usz bytes = ((usz)capacity + 7) / 8;
	h.used = pal::mem_alloc(d.inst.alloc, bytes, 1) ?? null;
	if (!h.used) return rhift::STATUS_OUT_OF_MEMORY;
	pal::mem_set(h.used, 0, bytes);
	if (!h.cpu_start || !h.gpu_start || !h.stride)
	{
		say(d.log, rhift::LOG_ERROR, "shader-visible descriptor heap: no CPU / GPU start or increment");
		return rhift::STATUS_INTERNAL;
	}
	return rhift::STATUS_OK;
}

fn void gpu_heap_close(NativeDevice* d, GpuHeap* h) @private
{
	if (h.used) pal::mem_free(d.inst.alloc, h.used);
	h.used = null;
	release(&h.heap);
}

<*
 Release the shader-visible pair (device_close, last reference; every group is gone by then).
*>
fn void shader_heaps_close(NativeDevice* d)
{
	ShaderHeaps* sh = d.shader_heaps;
	if (!sh) return;
	gpu_heap_close(d, &sh.views);
	gpu_heap_close(d, &sh.samplers);
	pal::mem_free(d.inst.alloc, sh);
	d.shader_heaps = null;
}

fn int device_bind_open(void* native, uint descriptors, uint samplers)
{
	NativeDevice* d = native;
	if (d.shader_heaps)  // shared native device: the first device_create sized it (H0-26)
	{
		ShaderHeaps* shared = d.shader_heaps;
		if (!shared.warned && (descriptors > shared.views.capacity || samplers > shared.samplers.capacity))
		{
			shared.warned = true;
			say(d.log, rhift::LOG_WARNING, "heap pair per adapter, first opener sizes it, shared: ",
				"a later device asked more capacity than granted (RhiftDeviceCaps reports the granted sizes)");
		}
		return rhift::STATUS_OK;
	}
	ShaderHeaps* sh = pal::mem_alloc(d.inst.alloc, ShaderHeaps::size, ShaderHeaps::alignment) ?? null;
	if (!sh) return rhift::STATUS_OUT_OF_MEMORY;
	pal::mem_set(sh, 0, ShaderHeaps::size);
	d.shader_heaps = sh;
	int status = gpu_heap_open(d, &sh.views, gen::D3D12_DESCRIPTOR_HEAP_TYPE_CBV_SRV_UAV, descriptors);
	if (!status) status = gpu_heap_open(d, &sh.samplers, gen::D3D12_DESCRIPTOR_HEAP_TYPE_SAMPLER, samplers);
	if (!d.info_queue1) drain(d);
	if (status) shader_heaps_close(d);
	return status;
}

fn bool bit(char* used, uint i) @inline @private => ((used[i >> 3] >> (i & 7)) & 1) != 0;

<*
 First-fit `n` contiguous free descriptors → `*first` (n 0: true, first 0). Full → false.
*>
fn bool range_take(GpuHeap* h, uint n, uint* first) @private
{
	*first = 0;
	if (!n) return true;
	uint run;
	for (uint i = 0; i < h.capacity; i++)
	{
		run = bit(h.used, i) ? 0 : run + 1;
		if (run < n) continue;
		uint start = i + 1 - n;
		for (uint k = start; k <= i; k++) h.used[k >> 3] |= (char)(1 << (k & 7));
		*first = start;
		return true;
	}
	return false;
}

fn void range_give(GpuHeap* h, uint first, uint n) @private
{
	for (uint k = first; k < first + n; k++) h.used[k >> 3] &= (char)~(1 << (k & 7));
}

fn gen::D3D12TextureAddressMode sampler_address(uint a) @private => address_mode(a);

fn int sampler_create(void* native_device, SamplerDesc* d, void** out)
{
	*out = null;
	NativeDevice* dev = native_device;
	NativeSampler* s = pal::mem_alloc(dev.inst.alloc, NativeSampler::size, NativeSampler::alignment) ?? null;
	if (!s) return rhift::STATUS_OUT_OF_MEMORY;
	pal::mem_set(s, 0, NativeSampler::size);
	s.dev = dev;
	// D3D12_ENCODE_BASIC_FILTER(min, mag, mip, NONE) = min << 4 | mag << 2 | mip (POINT 0, LINEAR 1).
	s.desc = {
		.filter = (gen::D3D12Filter)((d.min_filter << 4) | (d.mag_filter << 2) | d.mip_filter),
		.addressU = sampler_address(d.address_u),
		.addressV = sampler_address(d.address_v),
		.addressW = sampler_address(d.address_w),
		.maxAnisotropy = 1,
		.comparisonFunc = gen::D3D12_COMPARISON_FUNC_NEVER,
		.maxLOD = FLOAT32_MAX,
	};
	*out = s;
	return rhift::STATUS_OK;
}

fn void sampler_destroy(void* native)
{
	NativeSampler* s = native;
	if (!s) return;
	pal::mem_free(s.dev.inst.alloc, s);
}

fn bool in_table(LayoutBinding* b) @inline @private
	=> b.kind != rhift::BINDING_KIND_SAMPLER && !(b.flags & rhift::BINDING_FLAG_DYNAMIC_OFFSET);
fn bool in_sampler_table(LayoutBinding* b) @inline @private
	=> b.kind == rhift::BINDING_KIND_SAMPLER && !(b.flags & rhift::BINDING_FLAG_STATIC_SAMPLER);

fn ulong buffer_va(void* native) @private
{
	NativeBuffer* b = native;
	return ((gen::FnID3D12Resource_GetGPUVirtualAddress)slot(b.resource, gen::ID3D12RESOURCE_GETGPUVIRTUALADDRESS))(
		b.resource);
}

<*
 Write one table descriptor for binding `b` from `it` at CPU handle `dst`.
*>
fn void write_descriptor(NativeDevice* dev, LayoutBinding* b, BindItem* it, usz dst) @private
{
	gen::D3D12CpuDescriptorHandle h = { .ptr = dst };
	switch (b.kind)
	{
		case rhift::BINDING_KIND_UNIFORM_BUFFER:
			gen::D3D12ConstantBufferViewDesc cbv = { .bufferLocation = buffer_va(it.native) + it.offset,
				.sizeInBytes = (uint)((it.range + CBV_ALIGN - 1) & ~(ulong)(CBV_ALIGN - 1)) };
			((gen::FnID3D12Device_CreateConstantBufferView)slot(dev.device, gen::ID3D12DEVICE_CREATECONSTANTBUFFERVIEW))(
				dev.device, &cbv, h);
		case rhift::BINDING_KIND_STORAGE_BUFFER:
			uint unit = b.stride ? b.stride : 4;
			gen::D3D12ShaderResourceViewDesc srv = {
				.format = b.stride ? gen::DXGI_FORMAT_UNKNOWN : gen::DXGI_FORMAT_R32_TYPELESS,
				.viewDimension = gen::D3D12_SRV_DIMENSION_BUFFER,
				.shader4ComponentMapping = gen::D3D12_DEFAULT_SHADER_4_COMPONENT_MAPPING,
			};
			srv.buffer = { .firstElement = it.offset / unit, .numElements = (uint)(it.range / unit),
				.structureByteStride = b.stride, .flags = b.stride ? 0 : gen::D3D12_BUFFER_SRV_FLAG_RAW };
			NativeBuffer* buf = it.native;
			((gen::FnID3D12Device_CreateShaderResourceView)slot(dev.device, gen::ID3D12DEVICE_CREATESHADERRESOURCEVIEW))(
				dev.device, buf.resource, &srv, h);
		case rhift::BINDING_KIND_TEXTURE:
			NativeView* v = it.native;
			gen::D3D12CpuDescriptorHandle from = { .ptr = v.srv_cpu };  // the view keeps its SRV heap alive
			((gen::FnID3D12Device_CopyDescriptorsSimple)slot(dev.device, gen::ID3D12DEVICE_COPYDESCRIPTORSSIMPLE))(
				dev.device, 1, h, from, gen::D3D12_DESCRIPTOR_HEAP_TYPE_CBV_SRV_UAV);
		default:  // dynamic sampler
			NativeSampler* s = it.native;
			((gen::FnID3D12Device_CreateSampler)slot(dev.device, gen::ID3D12DEVICE_CREATESAMPLER))(dev.device, &s.desc, h);
	}
}

fn int group_create(void* native_device, void* layout, LayoutSet* s, BindItem* items, uint* dyn_items, uint dyn_count,
	void** out)
{
	*out = null;
	NativeDevice* dev = native_device;
	ShaderHeaps* sh = dev.shader_heaps;
	if (!sh) return rhift::STATUS_INTERNAL;
	// H.2f: the shared budget rule (Vulkan charges the same). A group with no view-table binding still takes its
	// 1-slot minimum as a real heap slot (never written or bound: the pipeline has no table param for that set).
	uint tables = rhift::group_view_slots(s);
	uint samplers = rhift::group_sampler_slots(s);
	NativeGroup* g = pal::mem_alloc(dev.inst.alloc, NativeGroup::size, NativeGroup::alignment) ?? null;
	if (!g) return rhift::STATUS_OUT_OF_MEMORY;
	pal::mem_set(g, 0, NativeGroup::size);
	g.dev = dev;
	if (!range_take(&sh.views, tables, &g.table_first))
	{
		pal::mem_free(dev.inst.alloc, g);
		say(dev.log, rhift::LOG_WARNING, "shader-visible CBV / SRV / UAV heap full (RhiftDeviceDesc.descriptor_capacity)");
		return rhift::STATUS_OUT_OF_MEMORY;
	}
	g.table_count = tables;
	if (!range_take(&sh.samplers, samplers, &g.sampler_first))
	{
		range_give(&sh.views, g.table_first, tables);
		pal::mem_free(dev.inst.alloc, g);
		say(dev.log, rhift::LOG_WARNING, "shader-visible sampler heap full (RhiftDeviceDesc.sampler_capacity)");
		return rhift::STATUS_OUT_OF_MEMORY;
	}
	g.sampler_count = samplers;
	uint t;
	uint sm;
	for (uint j = 0; j < s.binding_count; j++)
	{
		LayoutBinding* b = &s.bindings[j];
		if (in_table(b))
		{
			write_descriptor(dev, b, &items[j], sh.views.cpu_start + (usz)(g.table_first + t++) * sh.views.stride);
		}
		else if (in_sampler_table(b))
		{
			write_descriptor(dev, b, &items[j], sh.samplers.cpu_start + (usz)(g.sampler_first + sm++) * sh.samplers.stride);
		}
	}
	g.dyn_count = dyn_count;
	for (uint k = 0; k < dyn_count; k++)
	{
		BindItem* it = &items[dyn_items[k]];
		g.dyn_va[k] = buffer_va(it.native) + it.offset;
	}
	if (!dev.info_queue1) drain(dev);
	*out = g;
	return rhift::STATUS_OK;
}

fn void group_destroy(void* native)
{
	NativeGroup* g = native;
	if (!g) return;
	NativeDevice* dev = g.dev;
	ShaderHeaps* sh = dev.shader_heaps;
	if (sh)
	{
		range_give(&sh.views, g.table_first, g.table_count);
		range_give(&sh.samplers, g.sampler_first, g.sampler_count);
	}
	pal::mem_free(dev.inst.alloc, g);
}

fn void cmd_bind_group(void* native, void* pipeline, uint set, uint set_index, void* group, uint* dyn, uint dyn_count)
{
	NativeList* l = native;
	NativePipeline* p = pipeline;
	NativeGroup* g = group;
	ShaderHeaps* sh = l.dev.shader_heaps;
	SetParams* sp = &p.sets[set_index];
	if (!l.heaps_bound)
	{
		void*[2] heaps = { sh.views.heap, sh.samplers.heap };
		((gen::FnID3D12GraphicsCommandList_SetDescriptorHeaps)slot(l.list, gen::ID3D12GRAPHICSCOMMANDLIST_SETDESCRIPTORHEAPS))(
			l.list, 2, &heaps);
		l.heaps_bound = true;
	}
	if (sp.table != NO_PARAM)
	{
		gen::D3D12GpuDescriptorHandle h = { .ptr = sh.views.gpu_start + (ulong)g.table_first * sh.views.stride };
		((gen::FnID3D12GraphicsCommandList_SetGraphicsRootDescriptorTable)slot(l.list,
			gen::ID3D12GRAPHICSCOMMANDLIST_SETGRAPHICSROOTDESCRIPTORTABLE))(l.list, sp.table, h);
	}
	if (sp.samplers != NO_PARAM)
	{
		gen::D3D12GpuDescriptorHandle h = { .ptr = sh.samplers.gpu_start + (ulong)g.sampler_first * sh.samplers.stride };
		((gen::FnID3D12GraphicsCommandList_SetGraphicsRootDescriptorTable)slot(l.list,
			gen::ID3D12GRAPHICSCOMMANDLIST_SETGRAPHICSROOTDESCRIPTORTABLE))(l.list, sp.samplers, h);
	}
	for (uint k = 0; k < dyn_count && k < sp.dyn_count; k++)
	{
		((gen::FnID3D12GraphicsCommandList_SetGraphicsRootConstantBufferView)slot(l.list,
			gen::ID3D12GRAPHICSCOMMANDLIST_SETGRAPHICSROOTCONSTANTBUFFERVIEW))(l.list, sp.dyn_first + k,
			g.dyn_va[k] + dyn[k]);
	}
}

fn void cmd_copy_buffer_to_texture(void* native, void* buffer, ulong offset, uint row_pitch, void* texture, uint format,
	uint mip, Rect2D* rect)
{
	NativeList* l = native;
	NativeTexture* t = texture;
	NativeBuffer* b = buffer;
	gen::D3D12TextureCopyLocation src = { .pResource = b.resource, .type = gen::D3D12_TEXTURE_COPY_TYPE_PLACED_FOOTPRINT };
	src.placedFootprint = { .offset = offset, .footprint = { .format = dxgi_format(format), .width = rect.width,
		.height = rect.height, .depth = 1, .rowPitch = row_pitch } };
	gen::D3D12TextureCopyLocation dst = { .pResource = t.resource, .type = gen::D3D12_TEXTURE_COPY_TYPE_SUBRESOURCE_INDEX };
	dst.subresourceIndex = mip;
	gen::D3D12Box box = { .left = 0, .top = 0, .front = 0, .right = rect.width, .bottom = rect.height, .back = 1 };
	((gen::FnID3D12GraphicsCommandList_CopyTextureRegion)slot(l.list, gen::ID3D12GRAPHICSCOMMANDLIST_COPYTEXTUREREGION))(
		l.list, &dst, rect.x, rect.y, 0, &src, &box);
}

fn void cmd_copy_buffer(void* native, void* src, ulong src_offset, void* dst, ulong dst_offset, ulong size)
{
	NativeList* l = native;
	NativeBuffer* s = src;
	NativeBuffer* d = dst;
	((gen::FnID3D12GraphicsCommandList_CopyBufferRegion)slot(l.list, gen::ID3D12GRAPHICSCOMMANDLIST_COPYBUFFERREGION))(
		l.list, d.resource, dst_offset, s.resource, src_offset, size);
}
