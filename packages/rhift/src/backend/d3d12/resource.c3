// D3D12 buffers, 2D textures, texture views (M1 1.4 P / 1.5 P). Buffers + textures = committed resources (memory.c3);
// UPLOAD / READBACK buffers stay mapped for their life. A view = CPU descriptors (descriptor.c3): an SRV when the
// texture is SAMPLED, an RTV when it is a COLOR_ATTACHMENT. Callers (rhift/resource.c3) hold the instance mutex.
module rhift::backend::d3d12 @feat(WIN32);
import rhift, rhift::pal, rhift::core::text, rhift::backend::d3d12::gen;

const uint DEFAULT_SHADER_4_COMPONENT_MAPPING = 0x1688;  // D3D12_ENCODE_SHADER_4_COMPONENT_MAPPING(0, 1, 2, 3) (macro)

struct NativeBuffer
{
	NativeDevice* dev;
	void* resource;  // ID3D12Resource
	uint memory;
	bool mapped;
}

struct NativeTexture
{
	NativeDevice* dev;
	void* resource;  // ID3D12Resource
}

struct NativeView
{
	NativeDevice* dev;
	uint rtv;  // descriptor index or NO_DESCRIPTOR
	uint srv;
	usz rtv_cpu;  // its CPU handle (0 = none): readers never walk the chain, which may grow meanwhile
	usz srv_cpu;
	void* resource;  // the texture's ID3D12Resource, AddRef'd (LOAD_OP_DONT_CARE discards through it)
	uint mip;        // its subresource (one layer, plane 0)
}

fn gen::DXGIFormat dxgi_format(uint format) @private
{
	switch (format)
	{
		case rhift::FORMAT_RGBA8_UNORM: return gen::DXGI_FORMAT_R8G8B8A8_UNORM;
		case rhift::FORMAT_RGBA8_SRGB: return gen::DXGI_FORMAT_R8G8B8A8_UNORM_SRGB;
		case rhift::FORMAT_BGRA8_UNORM: return gen::DXGI_FORMAT_B8G8R8A8_UNORM;
		case rhift::FORMAT_BGRA8_SRGB: return gen::DXGI_FORMAT_B8G8R8A8_UNORM_SRGB;
		case rhift::FORMAT_R8_UNORM: return gen::DXGI_FORMAT_R8_UNORM;
		case rhift::FORMAT_RG8_UNORM: return gen::DXGI_FORMAT_R8G8_UNORM;
		case rhift::FORMAT_RGBA16_FLOAT: return gen::DXGI_FORMAT_R16G16B16A16_FLOAT;
		case rhift::FORMAT_R32_FLOAT: return gen::DXGI_FORMAT_R32_FLOAT;
		case rhift::FORMAT_R32_UINT: return gen::DXGI_FORMAT_R32_UINT;
		case rhift::FORMAT_RGBA32_FLOAT: return gen::DXGI_FORMAT_R32G32B32A32_FLOAT;
		default: return gen::DXGI_FORMAT_UNKNOWN;
	}
}

<*
 TYPELESS format of a castable class (RGBA8 / BGRA8: the only classes with more than one member).
*>
fn gen::DXGIFormat dxgi_typeless(uint format) @private
{
	switch (format)
	{
		case rhift::FORMAT_RGBA8_UNORM:
		case rhift::FORMAT_RGBA8_SRGB: return gen::DXGI_FORMAT_R8G8B8A8_TYPELESS;
		case rhift::FORMAT_BGRA8_UNORM:
		case rhift::FORMAT_BGRA8_SRGB: return gen::DXGI_FORMAT_B8G8R8A8_TYPELESS;
		default: return dxgi_format(format);
	}
}

<*
 H0-6: the texture lists a view format other than its own (core checked: same texel class), so views may cast.
*>
fn bool castable(TextureDesc* d) @private
{
	foreach (f : d.view_formats) if (f && f != d.format) return true;
	return false;
}

// D3D12 debug layer: a CPU-visible (UPLOAD / READBACK) buffer's width must be below this.
const ulong CPU_VISIBLE_BUFFER_LIMIT = 0xFFFF0000;

<*
 H.1 B9: sizes no allocation on this adapter can hold are refused before the driver sees them (on an RTX 5090 a
 2^40-byte CreateCommittedResource removed the device; WARP logged debug-layer errors). Bounds: the per-resource GPU
 VA range, the CPU-visible buffer limit, and dedicated + shared adapter memory (64 KiB placement granularity).
 Sizes under these that still do not fit right now stay the driver's E_OUTOFMEMORY. H.2a (OC6): an adapter that
 reports 0 dedicated + 0 shared memory (unknown, not empty) skips the memory bound only (INFO once per device).
*>
fn int buffer_fits(NativeDevice* dev, BufferDesc* d) @private
{
	ulong mem = dev.inst.mem_bytes[dev.adapter_index];
	if (!mem && !dev.mem_unknown_said)
	{
		dev.mem_unknown_said = true;  // buffer_create runs under the instance mutex; one NativeDevice per instance
		say(dev.log, rhift::LOG_INFO, "adapter reports 0 dedicated + 0 shared memory: buffer sizes not bounded by memory");
	}
	char[] why = buffer_fit_why(d.byte_size, d.memory, mem, dev.va_limit);
	if (!why.len) return rhift::STATUS_OK;
	TextBuf t;
	t.put("rhift d3d12: buffer_create OUT_OF_MEMORY: ");
	t.put_uint(d.byte_size);
	t.put(" bytes ");
	t.put(why);
	dev.log.line(rhift::LOG_WARNING, t.view());
	return rhift::STATUS_OUT_OF_MEMORY;
}

<*
 buffer_fits' bounds as a pure function (unit-tested): the refusal reason, or "" when `byte_size` fits.
 `mem_bytes` 0 = the adapter did not report its memory: that bound is skipped.
*>
fn char[] buffer_fit_why(ulong byte_size, uint memory, ulong mem_bytes, ulong va_limit)
{
	ulong size = (byte_size + 0xFFFF) & ~(ulong)0xFFFF;  // byte_size <= 2^40: no wrap
	char[] why;
	if (mem_bytes && size > mem_bytes) why = "larger than the adapter's dedicated + shared memory";
	if (memory != rhift::MEMORY_DEVICE && size >= CPU_VISIBLE_BUFFER_LIMIT)
	{
		why = "past the CPU-visible buffer limit (4 GiB - 64 KiB)";
	}
	if (size >= va_limit) why = "past the per-resource GPU virtual address range";
	return why;
}

fn int buffer_create(void* native_device, BufferDesc* d, void** out, void** mapped)
{
	*out = null;
	*mapped = null;
	NativeDevice* dev = native_device;
	int status = buffer_fits(dev, d);
	if (status) return status;
	NativeBuffer* b = pal::mem_alloc(dev.inst.alloc, NativeBuffer::size, NativeBuffer::alignment) ?? null;
	if (!b) return rhift::STATUS_OUT_OF_MEMORY;
	pal::mem_set(b, 0, NativeBuffer::size);
	b.dev = dev;
	b.memory = d.memory;
	gen::D3D12ResourceDesc desc = {
		.dimension = gen::D3D12_RESOURCE_DIMENSION_BUFFER,
		// UNIFORM: whole 256-B CBV blocks (a CBV's size is a 256 multiple; bindgroup.c3 rounds the view up).
		.width = d.usage & rhift::BUFFER_USAGE_UNIFORM ? (d.byte_size + 255) & ~(ulong)255 : d.byte_size,
		.height = 1,
		.depthOrArraySize = 1,
		.mipLevels = 1,
		.format = gen::DXGI_FORMAT_UNKNOWN,
		.sampleDesc = { .count = 1, .quality = 0 },
		.layout = gen::D3D12_TEXTURE_LAYOUT_ROW_MAJOR,
		.flags = gen::D3D12_RESOURCE_FLAG_NONE,
	};
	gen::D3D12ResourceStates state = gen::D3D12_RESOURCE_STATE_COMMON;
	switch (d.memory)
	{
		case rhift::MEMORY_UPLOAD: state = gen::D3D12_RESOURCE_STATE_GENERIC_READ;
		case rhift::MEMORY_READBACK: state = gen::D3D12_RESOURCE_STATE_COPY_DEST;
		default:
			if (d.usage & rhift::BUFFER_USAGE_STORAGE) desc.flags = gen::D3D12_RESOURCE_FLAG_ALLOW_UNORDERED_ACCESS;
	}
	status = committed_create(dev, d.memory, &desc, state, null, "ID3D12Device::CreateCommittedResource(buffer)",
		&b.resource);
	if (!status && d.memory != rhift::MEMORY_DEVICE)
	{
		status = map_persistent(dev, b.resource, d.memory, mapped);
		b.mapped = !status;
	}
	if (status)
	{
		buffer_destroy(b);
		return status;
	}
	*out = b;
	return rhift::STATUS_OK;
}

fn void buffer_destroy(void* native)
{
	NativeBuffer* b = native;
	if (!b) return;
	if (b.mapped) unmap(b.resource, b.memory);
	release(&b.resource);
	NativeDevice* dev = b.dev;
	pal::mem_free(dev.inst.alloc, b);
	if (!dev.info_queue1) drain(dev);
}

fn int texture_create(void* native_device, TextureDesc* d, void** out)
{
	*out = null;
	NativeDevice* dev = native_device;
	NativeTexture* t = pal::mem_alloc(dev.inst.alloc, NativeTexture::size, NativeTexture::alignment) ?? null;
	if (!t) return rhift::STATUS_OUT_OF_MEMORY;
	pal::mem_set(t, 0, NativeTexture::size);
	t.dev = dev;
	gen::D3D12ResourceDesc desc = {
		.dimension = gen::D3D12_RESOURCE_DIMENSION_TEXTURE2D,
		.width = d.width,
		.height = d.height,
		.depthOrArraySize = 1,
		.mipLevels = (ushort)d.mip_count,
		.format = castable(d) ? dxgi_typeless(d.format) : dxgi_format(d.format),
		.sampleDesc = { .count = 1, .quality = 0 },
		.layout = gen::D3D12_TEXTURE_LAYOUT_UNKNOWN,
		.flags = d.usage & rhift::TEXTURE_USAGE_COLOR_ATTACHMENT ? gen::D3D12_RESOURCE_FLAG_ALLOW_RENDER_TARGET
			: gen::D3D12_RESOURCE_FLAG_NONE,
	};
	// H0-2: optimized clear value (render targets only; the clear format is the texture's own, typed).
	gen::D3D12ClearValue clear = { .format = dxgi_format(d.format) };
	clear.color = d.clear_color;
	bool has_clear = (d.flags & rhift::TEXTURE_FLAG_CLEAR_VALUE) && (d.usage & rhift::TEXTURE_USAGE_COLOR_ATTACHMENT);
	int status = committed_create(dev, rhift::MEMORY_DEVICE, &desc, gen::D3D12_RESOURCE_STATE_COMMON,
		has_clear ? &clear : null, "ID3D12Device::CreateCommittedResource(texture)", &t.resource);
	if (status)
	{
		texture_destroy(t);
		return status;
	}
	*out = t;
	return rhift::STATUS_OK;
}

fn void texture_destroy(void* native)
{
	NativeTexture* t = native;
	if (!t) return;
	release(&t.resource);
	NativeDevice* dev = t.dev;
	pal::mem_free(dev.inst.alloc, t);
	if (!dev.info_queue1) drain(dev);
}

fn int view_create(void* native_device, void* texture, uint usage, uint format, uint mip_base, uint mip_count,
	void** out)
{
	*out = null;
	NativeDevice* dev = native_device;
	NativeTexture* t = texture;
	NativeView* v = pal::mem_alloc(dev.inst.alloc, NativeView::size, NativeView::alignment) ?? null;
	if (!v) return rhift::STATUS_OUT_OF_MEMORY;
	v.dev = dev;
	v.rtv = NO_DESCRIPTOR;
	v.srv = NO_DESCRIPTOR;
	v.rtv_cpu = 0;
	v.srv_cpu = 0;
	v.resource = t.resource;
	((gen::FnIUnknown_AddRef)slot(v.resource, gen::IUNKNOWN_ADDREF))(v.resource);
	v.mip = mip_base;
	gen::DXGIFormat f = dxgi_format(format);
	gen::D3D12CpuDescriptorHandle cpu;
	int status = rhift::STATUS_OK;
	if (usage & rhift::TEXTURE_USAGE_SAMPLED)
	{
		status = descriptor_take(dev, SRV, &v.srv, &cpu);
		if (!status)
		{
			v.srv_cpu = cpu.ptr;
			gen::D3D12ShaderResourceViewDesc srv = {
				.format = f,
				.viewDimension = gen::D3D12_SRV_DIMENSION_TEXTURE2D,
				.shader4ComponentMapping = DEFAULT_SHADER_4_COMPONENT_MAPPING,
			};
			srv.texture2D = { .mostDetailedMip = mip_base, .mipLevels = mip_count, .planeSlice = 0,
				.resourceMinLODClamp = 0 };
			((gen::FnID3D12Device_CreateShaderResourceView)slot(dev.device, gen::ID3D12DEVICE_CREATESHADERRESOURCEVIEW))(
				dev.device, t.resource, &srv, cpu);
		}
	}
	if (!status && (usage & rhift::TEXTURE_USAGE_COLOR_ATTACHMENT))
	{
		status = descriptor_take(dev, RTV, &v.rtv, &cpu);
		if (!status)
		{
			v.rtv_cpu = cpu.ptr;
			gen::D3D12RenderTargetViewDesc rtv = { .format = f, .viewDimension = gen::D3D12_RTV_DIMENSION_TEXTURE2D };
			rtv.texture2D = { .mipSlice = mip_base, .planeSlice = 0 };
			((gen::FnID3D12Device_CreateRenderTargetView)slot(dev.device, gen::ID3D12DEVICE_CREATERENDERTARGETVIEW))(
				dev.device, t.resource, &rtv, cpu);
		}
	}
	if (!dev.info_queue1) drain(dev);
	if (status)
	{
		view_destroy(v);
		return status;
	}
	*out = v;
	return rhift::STATUS_OK;
}

fn void view_destroy(void* native)
{
	NativeView* v = native;
	if (!v) return;
	NativeDevice* dev = v.dev;
	descriptor_give(dev, RTV, v.rtv);
	descriptor_give(dev, SRV, v.srv);
	release(&v.resource);
	pal::mem_free(dev.inst.alloc, v);
}
