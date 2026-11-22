// Resource entries (M1 1.4 / 1.5 P): buffers (memory DEVICE / UPLOAD / READBACK, persistent map, bounded write),
// 2D textures, texture views. Each slot (owner = device) holds a core object in `data` (BufferObj / TextureObj /
// ViewObj) that carries what validation needs plus the backend object (`native`). Every entry runs under the instance
// mutex (create / destroy / query / write alike): a core object is freed only under it, so no entry can read one a
// concurrent destroy frees. Destroying a buffer / texture / view first drains the device's queues (blocking-destroy
// stand-in, M1-OC7; queue.c3 device_drain). A view names its texture by slot index (owner stays the device, so
// owned_slot + the device teardown sweep work unchanged); texture_destroy releases its views first.
module rhift;
import rhift::pal, rhift::core::handle;

struct BufferObj
{
	ulong byte_size;
	uint usage;
	uint memory;
	void* mapped;   // UPLOAD / READBACK: CPU address for the buffer's life; DEVICE: null
	void* native;   // backend buffer object
}

struct TextureObj
{
	uint format;
	uint usage;
	uint width;
	uint height;
	uint mips;
	uint[4] view_formats;
	uint swapchain;  // swapchain image: its swapchain's slot index + 1 (host destroy refused); 0 = host texture
	void* native;
}

struct ViewObj
{
	uint texture;   // slot index of the texture
	uint format;
	uint mip_base;
	uint mip_count;
	bool swapchain;  // the view swapchain_acquire hands out (host destroy refused)
	void* native;
}

<*
 Texel class for view-format compatibility: RGBA8 UNORM / SRGB share one, BGRA8 UNORM / SRGB another, every other
 known format its own. 0 = unknown format.
*>
fn uint format_class(uint format)
{
	switch (format)
	{
		case FORMAT_RGBA8_UNORM:
		case FORMAT_RGBA8_SRGB: return 100;
		case FORMAT_BGRA8_UNORM:
		case FORMAT_BGRA8_SRGB: return 101;
		default: return format >= 1 && format <= FORMAT_LAST ? format : 0;
	}
}

<*
 Texel kind of a format (TEXEL_FLOAT / HALF / INT / UINT: what a shader reads, what a clear value converts to). Every
 known format is listed (unit test: none returns 0), so a new integer format cannot silently take the float path.
 0 = unknown format.
*>
fn uint format_texel(uint format)
{
	switch (format)
	{
		case FORMAT_RGBA8_UNORM:
		case FORMAT_RGBA8_SRGB:
		case FORMAT_BGRA8_UNORM:
		case FORMAT_BGRA8_SRGB:
		case FORMAT_R8_UNORM:
		case FORMAT_RG8_UNORM:
		case FORMAT_R32_FLOAT:
		case FORMAT_RGBA32_FLOAT: return TEXEL_FLOAT;
		case FORMAT_RGBA16_FLOAT: return TEXEL_HALF;
		case FORMAT_R32_UINT: return TEXEL_UINT;
		default: return 0;
	}
}

fn void* Instance.obj_alloc(&self, usz size, usz alignment)
{
	void* p = pal::mem_alloc(&self.alloc, size, alignment) ?? null;
	if (p) pal::mem_set(p, 0, size);
	return p;
}

// ---- buffers ----

fn int buffer_create(Instance* inst, Device device, BufferDesc* desc, Buffer* out)
{
	if (!out) return STATUS_INVALID_ARG;
	*out = {};
	if (!instance_ok(inst)) return STATUS_INVALID_ARG;
	BufferDesc d;
	int status = read_desc(desc, BUFFER_DESC_MIN_SIZE, BufferDesc::size, &d);
	if (status) return status;
	if (!d.usage || !d.byte_size || d.byte_size > MAX_BUFFER_SIZE) return STATUS_INVALID_ARG;
	if (d.usage & ~BUFFER_USAGE_ALL || d.flags) return STATUS_UNSUPPORTED;  // CONCURRENT / DEDICATED reserved (F6)
	// Usage x memory: the one matrix every backend meets (D3D12 UPLOAD stays GENERIC_READ, READBACK stays COPY_DEST).
	switch (d.memory)
	{
		case MEMORY_DEVICE: break;
		case MEMORY_UPLOAD: if (d.usage & (BUFFER_USAGE_STORAGE | BUFFER_USAGE_COPY_DST)) return STATUS_INVALID_ARG;
		case MEMORY_READBACK: if (d.usage != BUFFER_USAGE_COPY_DST) return STATUS_INVALID_ARG;
		default: return STATUS_INVALID_ARG;
	}
	inst.lock.lock();
	defer inst.lock.unlock();
	Slot* dev;
	status = inst.device_slot(device, &dev);
	if (status) return status;
	ulong h = inst.table.alloc(TYPE_BUFFER, handle::index_of(device.v));
	if (!h) return STATUS_OUT_OF_MEMORY;
	uint index = handle::index_of(h);
	BufferObj* b = inst.obj_alloc(BufferObj::size, BufferObj::alignment);
	if (!b)
	{
		inst.table.release(index);
		return STATUS_OUT_OF_MEMORY;
	}
	b.byte_size = d.byte_size;
	b.usage = d.usage;
	b.memory = d.memory;
	status = backend_buffer_create(inst, dev, &d, &b.native, &b.mapped);
	if (status)
	{
		pal::mem_free(&inst.alloc, b);
		inst.table.release(index);
		return status;
	}
	inst.table.slots[index].data = (ulong)(uptr)b;
	out.v = h;
	return STATUS_OK;
}

fn int buffer_destroy(Instance* inst, Device device, Buffer buffer)
{
	if (!instance_ok(inst)) return STATUS_INVALID_ARG;
	inst.lock.lock();
	defer inst.lock.unlock();
	Slot* s;
	int status = inst.owned_slot(device, buffer.v, TYPE_BUFFER, &s);
	if (status) return status;
	device_drain(inst, s.owner);
	resource_free(inst, s);
	inst.table.release(handle::index_of(buffer.v));
	return STATUS_OK;
}

fn int buffer_byte_size(Instance* inst, Device device, Buffer buffer, ulong* out)
{
	if (!out) return STATUS_INVALID_ARG;
	*out = 0;
	if (!instance_ok(inst)) return STATUS_INVALID_ARG;
	inst.lock.lock();
	defer inst.lock.unlock();
	Slot* s;
	int status = inst.owned_slot(device, buffer.v, TYPE_BUFFER, &s);
	if (status) return status;
	*out = ((BufferObj*)(uptr)s.data).byte_size;
	return STATUS_OK;
}

fn int buffer_map(Instance* inst, Device device, Buffer buffer, void** out)
{
	if (!out) return STATUS_INVALID_ARG;
	*out = null;
	if (!instance_ok(inst)) return STATUS_INVALID_ARG;
	inst.lock.lock();
	defer inst.lock.unlock();
	Slot* s;
	int status = inst.owned_slot(device, buffer.v, TYPE_BUFFER, &s);
	if (status) return status;
	BufferObj* b = (BufferObj*)(uptr)s.data;
	if (b.memory == MEMORY_DEVICE || !b.mapped) return STATUS_INVALID_ARG;
	*out = b.mapped;
	return STATUS_OK;
}

fn int buffer_write(Instance* inst, Device device, Buffer buffer, ulong offset, void* bytes, ulong byte_count)
{
	if (!instance_ok(inst)) return STATUS_INVALID_ARG;
	inst.lock.lock();
	defer inst.lock.unlock();
	Slot* s;
	int status = inst.owned_slot(device, buffer.v, TYPE_BUFFER, &s);
	if (status) return status;
	BufferObj* b = (BufferObj*)(uptr)s.data;
	if (b.memory != MEMORY_UPLOAD || !b.mapped) return STATUS_INVALID_ARG;
	// Trust boundary: never offset + count (wraps); both against the size.
	if (offset > b.byte_size || byte_count > b.byte_size - offset) return STATUS_INVALID_ARG;
	if (!byte_count) return STATUS_OK;
	if (!bytes) return STATUS_INVALID_ARG;
	pal::mem_copy((char*)b.mapped + (usz)offset, bytes, (usz)byte_count);
	return STATUS_OK;
}

// ---- textures ----

fn bool bytes_set(void* p, usz n) @private
{
	char* c = p;
	for (usz i = 0; i < n; i++) if (c[i]) return true;
	return false;
}

fn int texture_create(Instance* inst, Device device, TextureDesc* desc, Texture* out)
{
	if (!out) return STATUS_INVALID_ARG;
	*out = {};
	if (!instance_ok(inst)) return STATUS_INVALID_ARG;
	TextureDesc d;
	int status = read_desc(desc, TEXTURE_DESC_MIN_SIZE, TextureDesc::size, &d);
	if (status) return status;
	if (d.flags & ~TEXTURE_FLAGS_ALL || d.reserved0) return STATUS_UNSUPPORTED;
	if (d.dim > TEXTURE_DIM_CUBE) return STATUS_INVALID_ARG;
	if (d.dim != TEXTURE_DIM_2D) return STATUS_UNSUPPORTED;  // 1D / 3D / cube: later
	if (!format_class(d.format)) return STATUS_INVALID_ARG;
	if (!d.usage) return STATUS_INVALID_ARG;
	if (d.usage & ~TEXTURE_USAGE_ALL) return STATUS_UNSUPPORTED;
	if (!d.width || !d.height) return STATUS_INVALID_ARG;
	if (d.memory > MEMORY_READBACK) return STATUS_INVALID_ARG;
	if (d.memory != MEMORY_DEVICE) return STATUS_UNSUPPORTED;
	if (d.depth_or_layers > 1 || d.sample_count > 1) return STATUS_UNSUPPORTED;  // arrays, MSAA: later
	// 2.4b (3.5 mips pulled forward): full chain at most (1 + floor(log2(max(width, height)))); attachments: one mip.
	uint chain = 1;
	for (uint e = d.width > d.height ? d.width : d.height; e > 1; e >>= 1) chain++;
	if (d.mip_count > chain) return STATUS_INVALID_ARG;
	if (d.mip_count > 1 && (d.usage & TEXTURE_USAGE_COLOR_ATTACHMENT)) return STATUS_UNSUPPORTED;
	foreach (f : d.view_formats)
	{
		if (f && format_class(f) != format_class(d.format)) return STATUS_INVALID_ARG;
	}
	// H.2b OC3: a clear value needs CLEAR_VALUE on a COLOR_ATTACHMENT texture; a clear_* field the texture does not use
	// must be 0, compared as bytes (-0.0 / NaN count as set). Color formats use clear_color only (depth formats: later).
	if (d.flags & TEXTURE_FLAG_CLEAR_VALUE)
	{
		if (!(d.usage & TEXTURE_USAGE_COLOR_ATTACHMENT)) return STATUS_INVALID_ARG;
	}
	else if (bytes_set(&d.clear_color, float[4]::size))
	{
		return STATUS_INVALID_ARG;
	}
	if (bytes_set(&d.clear_depth, float::size) || d.clear_stencil) return STATUS_INVALID_ARG;
	d.depth_or_layers = 1;
	if (!d.mip_count) d.mip_count = 1;
	d.sample_count = 1;
	clear_canon(d.format, &d.clear_color);  // the D3D12 optimized clear value must equal the canonical clear
	inst.lock.lock();
	defer inst.lock.unlock();
	Slot* dev;
	status = inst.device_slot(device, &dev);
	if (status) return status;
	DeviceCaps caps;
	backend_device_caps(inst, dev, &caps);
	if (d.width > caps.max_texture_2d || d.height > caps.max_texture_2d) return STATUS_INVALID_ARG;
	ulong h = inst.table.alloc(TYPE_TEXTURE, handle::index_of(device.v));
	if (!h) return STATUS_OUT_OF_MEMORY;
	uint index = handle::index_of(h);
	TextureObj* t = inst.obj_alloc(TextureObj::size, TextureObj::alignment);
	if (!t)
	{
		inst.table.release(index);
		return STATUS_OUT_OF_MEMORY;
	}
	t.format = d.format;
	t.usage = d.usage;
	t.width = d.width;
	t.height = d.height;
	t.mips = d.mip_count;
	t.view_formats = d.view_formats;
	status = backend_texture_create(inst, dev, &d, &t.native);
	if (status)
	{
		pal::mem_free(&inst.alloc, t);
		inst.table.release(index);
		return status;
	}
	inst.table.slots[index].data = (ulong)(uptr)t;
	out.v = h;
	return STATUS_OK;
}

<*
 H.1 B10: canonical clear colour for a target format, applied before any backend sees it so D3D12 and Vulkan agree.
 Integer (R32_UINT) components: NaN / <= 0 -> 0, truncate toward zero, saturate at 4294967040 (the largest float below
 2^32: ClearRenderTargetView takes floats, so 2^32 - 1 is not expressible; NVIDIA D3D12 wraps larger values mod 2^32
 where WARP clamps). Float / UNORM / sRGB formats pass through.
*>
fn void clear_canon(uint format, float[4]* c)
{
	switch (format_texel(format))
	{
		case TEXEL_UINT:
			for (uint i = 0; i < 4; i++) (*c)[i] = (float)clear_uint((*c)[i]);
		case TEXEL_INT:
			for (uint i = 0; i < 4; i++) (*c)[i] = (float)clear_int((*c)[i]);
		default:
			break;
	}
}

<*
 One rule for an unsigned-integer clear component (core canonicalization and the Vulkan clear value both use it): NaN /
 <= 0 -> 0, truncate toward zero, saturate at 4294967040 = 0xFFFFFF00 (the largest float below 2^32, so the result
 round-trips through a float exactly; D3D12 clears through floats). Idempotent.
*>
fn uint clear_uint(float f)
{
	if (!(f > 0.0f)) return 0;  // NaN, negative, zero
	if (f >= CLEAR_UINT_MAX) return 0xFFFF_FF00;
	return (uint)f;             // in range: truncates toward zero
}

<*
 Signed counterpart: NaN -> 0, truncate toward zero, saturate at [-2^31, 2147483520 = 0x7FFFFF80] (the largest float
 below 2^31). Idempotent. No signed-integer format exists yet; kept with clear_uint so a new one has its rule.
*>
fn int clear_int(float f)
{
	if (f != f) return 0;  // NaN
	if (f >= CLEAR_INT_MAX) return 0x7FFF_FF80;
	if (f <= -2147483648.0f) return (int)0x8000_0000u;
	return (int)f;
}

const float CLEAR_UINT_MAX = 4294967040.0f;
const float CLEAR_INT_MAX = 2147483520.0f;

fn int texture_destroy(Instance* inst, Device device, Texture texture)
{
	if (!instance_ok(inst)) return STATUS_INVALID_ARG;
	inst.lock.lock();
	defer inst.lock.unlock();
	Slot* s;
	int status = inst.owned_slot(device, texture.v, TYPE_TEXTURE, &s);
	if (status) return status;
	if (((TextureObj*)(uptr)s.data).swapchain) return STATUS_INVALID_ARG;  // owned by its swapchain
	device_drain(inst, s.owner);
	uint index = handle::index_of(texture.v);
	texture_free_views(inst, index);
	resource_free(inst, s);
	inst.table.release(index);
	return STATUS_OK;
}

<*
 Release every view of the texture at slot `index` (caller holds the instance mutex, queues drained).
*>
fn void texture_free_views(Instance* inst, uint index)
{
	for (uint i = 0; i < inst.table.high_water; i++)
	{
		Slot* v = &inst.table.slots[i];
		if (v.type != TYPE_TEXTURE_VIEW || ((ViewObj*)(uptr)v.data).texture != index) continue;
		resource_free(inst, v);
		inst.table.release(i);
	}
}

fn int texture_view_create(Instance* inst, Device device, Texture texture, TextureViewDesc* desc, TextureView* out)
{
	if (!out) return STATUS_INVALID_ARG;
	*out = {};
	if (!instance_ok(inst)) return STATUS_INVALID_ARG;
	TextureViewDesc d;
	int status = read_desc(desc, TextureViewDesc::size, TextureViewDesc::size, &d);
	if (status) return status;
	if (d.flags || d.reserved0) return STATUS_UNSUPPORTED;
	inst.lock.lock();
	defer inst.lock.unlock();
	Slot* ts;
	status = inst.owned_slot(device, texture.v, TYPE_TEXTURE, &ts);
	if (status) return status;
	TextureObj* t = (TextureObj*)(uptr)ts.data;
	if (!(t.usage & (TEXTURE_USAGE_SAMPLED | TEXTURE_USAGE_COLOR_ATTACHMENT))) return STATUS_INVALID_ARG;
	uint format = d.format ? d.format : t.format;
	if (format != t.format)
	{
		bool listed = false;
		foreach (f : t.view_formats) if (f == format) listed = true;
		if (!listed) return STATUS_INVALID_ARG;  // listed = castable texture (TYPELESS / MUTABLE_FORMAT, H0c)
	}
	if (d.mip_base >= t.mips) return STATUS_INVALID_ARG;
	uint count = d.mip_count ? d.mip_count : t.mips - d.mip_base;
	if (count > t.mips - d.mip_base) return STATUS_INVALID_ARG;
	Slot* dev;
	inst.device_slot(device, &dev);
	ulong h = inst.table.alloc(TYPE_TEXTURE_VIEW, handle::index_of(device.v));
	if (!h) return STATUS_OUT_OF_MEMORY;
	uint index = handle::index_of(h);
	ViewObj* v = inst.obj_alloc(ViewObj::size, ViewObj::alignment);
	if (!v)
	{
		inst.table.release(index);
		return STATUS_OUT_OF_MEMORY;
	}
	v.texture = handle::index_of(texture.v);
	v.format = format;
	v.mip_base = d.mip_base;
	v.mip_count = count;
	status = backend_view_create(inst, dev, t.native, t.usage, format, d.mip_base, count, &v.native);
	if (status)
	{
		pal::mem_free(&inst.alloc, v);
		inst.table.release(index);
		return status;
	}
	inst.table.slots[index].data = (ulong)(uptr)v;
	out.v = h;
	return STATUS_OK;
}

fn int texture_view_destroy(Instance* inst, Device device, TextureView view)
{
	if (!instance_ok(inst)) return STATUS_INVALID_ARG;
	inst.lock.lock();
	defer inst.lock.unlock();
	Slot* s;
	int status = inst.owned_slot(device, view.v, TYPE_TEXTURE_VIEW, &s);
	if (status) return status;
	if (((ViewObj*)(uptr)s.data).swapchain) return STATUS_INVALID_ARG;  // owned by its swapchain
	device_drain(inst, s.owner);
	resource_free(inst, s);
	inst.table.release(handle::index_of(view.v));
	return STATUS_OK;
}

<*
 Free the core object (+ its backend object) of a resource / pipeline / pool slot; `data` = 0 after. Other types:
 no-op.
 The caller releases the slot; a texture's views must already be gone.
*>
fn void resource_free(Instance* inst, Slot* s)
{
	void* obj = (void*)(uptr)s.data;
	if (!obj) return;
	switch (s.type)
	{
		case TYPE_BUFFER: backend_buffer_destroy(inst, ((BufferObj*)obj).native);
		case TYPE_TEXTURE: backend_texture_destroy(inst, ((TextureObj*)obj).native);
		case TYPE_TEXTURE_VIEW: backend_view_destroy(inst, ((ViewObj*)obj).native);
		case TYPE_PIPELINE_LAYOUT:
			layout_unref(inst, obj);  // the handle's reference; live pipelines keep the object
			s.data = 0;
			return;
		case TYPE_PIPELINE:
			pipeline_free(inst, obj);
			s.data = 0;
			return;
		case TYPE_COMMAND_POOL:
			pool_free(inst, obj);  // its list entries too (command.c3)
			s.data = 0;
			return;
		case TYPE_COMMAND_LIST:
			s.data = 0;  // the entry belongs to its pool
			return;
		case TYPE_SWAPCHAIN:
			swapchain_free(inst, obj);  // its image slots too (swapchain.c3)
			s.data = 0;
			return;
		case TYPE_SAMPLER: backend_sampler_destroy(inst, ((SamplerObj*)obj).native);
		case TYPE_BIND_GROUP:
			group_free(inst, obj);  // + its layout reference (bind.c3)
			s.data = 0;
			return;
		default: return;
	}
	pal::mem_free(&inst.alloc, obj);
	s.data = 0;
}
