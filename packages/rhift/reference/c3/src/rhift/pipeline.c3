// Pipeline entries (M1 1.7 P): pipeline layouts (lane S schema 1: push block + typed sets) and graphics pipelines.
// Trust boundary: every host array / string is copied into library memory first (layout sets + bindings into the
// LayoutObj tail, pipeline streams / attrs / semantics / entries onto the stack), then validated, and only the
// copies reach the backend (no host re-read between check and use). Shader blobs are not copied (up to 16 MiB):
// host contract = unchanged during the call; their container is checked here per backend before any driver sees
// them. A pipeline holds a reference on its layout (LayoutObj.refs: the layout handle + one per pipeline), so the
// layout's handle may be destroyed first; the backend layout dies with the last reference. All entries run under
// the instance mutex (as resources); destroys drain the device's queues first (M1-OC7).
module rhift;
import rhift::pal, rhift::core::handle, rhift::core::text, rhift::core::bytes;

const uint DXBC_MAGIC = 0x43425844;  // "DXBC" little-endian
const uint SPIRV_MAGIC = 0x07230203;
const uint DXBC_HEADER_BYTES = 32;   // magic, 16 B digest, u16 major / minor, u32 total size, u32 chunk count
const uint SPIRV_HEADER_BYTES = 20;  // 5 words

struct LayoutObj
{
	uint refs;                      // the layout's handle + one per live pipeline made from it
	uint binding_total;
	PushConstantsDesc push;         // size 0 = no push block
	LayoutSet[MAX_LAYOUT_SETS] sets; // `bindings` point into the tail
	uint set_count;
	void* native;
	// LayoutBinding[binding_total] follows (LayoutObj::size is a multiple of 8)
}

struct PipelineObj
{
	LayoutObj* layout;
	uint topology;
	uint color_count;
	uint[MAX_COLOR_TARGETS] color_formats;
	uint stream_count;
	uint[MAX_VERTEX_STREAMS] strides;
	uint[MAX_VERTEX_STREAMS] stream_ends;  // per stream: max attribute offset + bytes (0 = no attribute reads it)
	uint per_instance;                      // bit i = stream i steps per instance
	void* native;
}

fn uint vertex_format_bytes(uint format)
{
	switch (format)
	{
		case VERTEX_FORMAT_FLOAT32:
		case VERTEX_FORMAT_UINT32:
		case VERTEX_FORMAT_SINT32:
		case VERTEX_FORMAT_UNORM8X4: return 4;
		case VERTEX_FORMAT_FLOAT32X2:
		case VERTEX_FORMAT_UINT32X2:
		case VERTEX_FORMAT_SINT32X2: return 8;
		case VERTEX_FORMAT_FLOAT32X3:
		case VERTEX_FORMAT_UINT32X3:
		case VERTEX_FORMAT_SINT32X3: return 12;
		case VERTEX_FORMAT_FLOAT32X4:
		case VERTEX_FORMAT_UINT32X4:
		case VERTEX_FORMAT_SINT32X4: return 16;
		default: return 0;
	}
}

fn bool format_blendable(uint format) @inline => format >= FORMAT_RGBA8_UNORM && format <= FORMAT_RGBA16_FLOAT;

fn bool color_factor(uint f) @inline
	=> f == BLEND_FACTOR_SRC_COLOR || f == BLEND_FACTOR_ONE_MINUS_SRC_COLOR || f == BLEND_FACTOR_DST_COLOR
	|| f == BLEND_FACTOR_ONE_MINUS_DST_COLOR || f == BLEND_FACTOR_SRC1_COLOR || f == BLEND_FACTOR_ONE_MINUS_SRC1_COLOR;

<*
 One used colour target (2.4f, rhift.h RhiftColorTarget check order). On OK the target is normalised for the
 backends: PREMULTIPLIED / ALPHA become CUSTOM with their factors, so backends map NONE (off) or CUSTOM only.
*>
fn int color_target_check(ColorTarget* c) @private
{
	if (c.reserved0 || c.write_disable & ~(uint)0xF) return STATUS_UNSUPPORTED;
	if (!format_class(c.format) || c.blend > BLEND_CUSTOM) return STATUS_INVALID_ARG;
	if (c.blend && !format_blendable(c.format)) return STATUS_INVALID_ARG;
	if (c.blend != BLEND_CUSTOM)
	{
		bool set = c.src_color || c.dst_color || c.color_op || c.src_alpha || c.dst_alpha || c.alpha_op;
		if (set) return STATUS_INVALID_ARG;
		if (c.blend == BLEND_NONE) return STATUS_OK;
		c.src_color = c.blend == BLEND_ALPHA ? BLEND_FACTOR_SRC_ALPHA : BLEND_FACTOR_ONE;
		c.dst_color = BLEND_FACTOR_ONE_MINUS_SRC_ALPHA;
		c.src_alpha = BLEND_FACTOR_ONE;
		c.dst_alpha = BLEND_FACTOR_ONE_MINUS_SRC_ALPHA;
		c.color_op = BLEND_OP_ADD;
		c.alpha_op = BLEND_OP_ADD;
		c.blend = BLEND_CUSTOM;
		return STATUS_OK;
	}
	uint[4] factors = { c.src_color, c.dst_color, c.src_alpha, c.dst_alpha };
	foreach (f : factors) if (!f || f > BLEND_FACTOR_ONE_MINUS_SRC1_ALPHA) return STATUS_INVALID_ARG;
	if (!c.color_op || c.color_op > BLEND_OP_MAX || !c.alpha_op || c.alpha_op > BLEND_OP_MAX) return STATUS_INVALID_ARG;
	if (color_factor(c.src_alpha) || color_factor(c.dst_alpha)) return STATUS_INVALID_ARG;
	foreach (f : factors) if (f > BLEND_FACTOR_SRC_ALPHA_SATURATE) return STATUS_UNSUPPORTED;  // constant / dual source
	return STATUS_OK;
}

// ---- layouts ----

<*
 One binding of a set (a library copy): INVALID_ARG / UNSUPPORTED per the rhift.h layout rules. Order: reserved field
 + unknown flag bits (UNSUPPORTED), then every INVALID_ARG rule, then the not-yet-supported features (UNSUPPORTED).
 count 0 is normalised to 1 in the copy (group fit compares binding lists bytewise).
*>
fn int binding_check(LayoutBinding* b) @private
{
	const uint KNOWN_FLAGS = BINDING_FLAG_DYNAMIC_OFFSET | BINDING_FLAG_STATIC_SAMPLER | BINDING_FLAG_PARTIALLY_BOUND
		| BINDING_FLAG_UPDATE_AFTER_BIND;
	if (b.reserved0) return STATUS_UNSUPPORTED;
	if (b.flags & ~KNOWN_FLAGS) return STATUS_UNSUPPORTED;
	if (b.binding > MAX_BINDING_INDEX) return STATUS_INVALID_ARG;
	bool tex = b.kind == BINDING_KIND_TEXTURE || b.kind == BINDING_KIND_STORAGE_TEXTURE;
	if (b.kind < BINDING_KIND_UNIFORM_BUFFER || b.kind > BINDING_KIND_SAMPLER) return STATUS_INVALID_ARG;
	if ((b.flags & BINDING_FLAG_DYNAMIC_OFFSET) && b.kind != BINDING_KIND_UNIFORM_BUFFER) return STATUS_INVALID_ARG;
	if ((b.flags & BINDING_FLAG_STATIC_SAMPLER) && b.kind != BINDING_KIND_SAMPLER) return STATUS_INVALID_ARG;
	if (b.stages & ~(STAGE_VERTEX | STAGE_FRAGMENT | STAGE_COMPUTE)) return STATUS_INVALID_ARG;
	if (tex)
	{
		if (b.shape < SHAPE_1D || b.shape > SHAPE_2D_MS_ARRAY) return STATUS_INVALID_ARG;
		if (b.texel < TEXEL_FLOAT || b.texel > TEXEL_UINT || b.texel_components > 4) return STATUS_INVALID_ARG;
	}
	else if (b.shape || b.texel || b.texel_components) return STATUS_INVALID_ARG;
	if (b.kind != BINDING_KIND_STORAGE_TEXTURE && b.format) return STATUS_INVALID_ARG;
	if (b.kind == BINDING_KIND_STORAGE_BUFFER)
	{
		if (b.access < ACCESS_READ || b.access > ACCESS_READ_WRITE) return STATUS_INVALID_ARG;
		if (b.stride % 4 || b.stride > MAX_STORAGE_STRIDE) return STATUS_INVALID_ARG;
	}
	else if (b.access || b.stride) return STATUS_INVALID_ARG;
	if (b.flags & BINDING_FLAG_STATIC_SAMPLER)
	{
		if (b.filter > FILTER_LINEAR || b.address > ADDRESS_MIRROR) return STATUS_INVALID_ARG;
		if (b.max_anisotropy > 16) return STATUS_INVALID_ARG;
	}
	else if (b.filter || b.address || b.compare || b.max_anisotropy) return STATUS_INVALID_ARG;
	// Not yet supported (shapes valid above).
	if (b.count == 0) b.count = 1;
	if (b.count != 1) return STATUS_UNSUPPORTED;  // binding arrays (T2), incl. BINDING_COUNT_RUNTIME
	if (b.flags & (BINDING_FLAG_PARTIALLY_BOUND | BINDING_FLAG_UPDATE_AFTER_BIND)) return STATUS_UNSUPPORTED;
	if (b.shape == SHAPE_2D_MS || b.shape == SHAPE_2D_MS_ARRAY) return STATUS_UNSUPPORTED;  // M3 MSAA
	if (b.compare || b.max_anisotropy > 1) return STATUS_UNSUPPORTED;                     // M3 samplers
	// B9: read-write storage needs the STORAGE_RW feature (device_create enables no features yet).
	if (b.kind == BINDING_KIND_STORAGE_TEXTURE) return STATUS_UNSUPPORTED;
	if (b.kind == BINDING_KIND_STORAGE_BUFFER && b.access == ACCESS_READ_WRITE) return STATUS_UNSUPPORTED;
	return STATUS_OK;
}

<*
 Portable root budget (rhift.h): = the DWORDs of the D3D12 root signature this layout maps to.
*>
fn uint layout_root_dwords(LayoutObj* l)
{
	uint cost = l.push.size / 4;
	for (uint i = 0; i < l.set_count; i++)
	{
		bool table;
		bool samplers;
		LayoutSet* s = &l.sets[i];
		for (uint j = 0; j < s.binding_count; j++)
		{
			LayoutBinding* b = &s.bindings[j];
			switch (b.kind)
			{
				case BINDING_KIND_UNIFORM_BUFFER:
					if (b.flags & BINDING_FLAG_DYNAMIC_OFFSET)
					{
						cost += 2;
					}
					else
					{
						table = true;
					}
				case BINDING_KIND_SAMPLER: if (!(b.flags & BINDING_FLAG_STATIC_SAMPLER)) samplers = true;
				default: table = true;
			}
		}
		if (table) cost++;
		if (samplers) cost++;
	}
	return cost;
}

fn int pipeline_layout_create(Instance* inst, Device device, PipelineLayoutDesc* desc, PipelineLayout* out)
{
	if (!out) return STATUS_INVALID_ARG;
	*out = {};
	if (!instance_ok(inst)) return STATUS_INVALID_ARG;
	PipelineLayoutDesc d;
	int status = read_desc(desc, PipelineLayoutDesc::size, PipelineLayoutDesc::size, &d);
	if (status) return status;
	if (d.flags || d.reserved0) return STATUS_UNSUPPORTED;  // LAYOUT_FLAG_DESCRIPTOR_HEAP reserved (F12)
	if (d.set_count > MAX_LAYOUT_SETS || (d.set_count && !d.sets)) return STATUS_INVALID_ARG;
	PushConstantsDesc push;
	if (d.push)
	{
		pal::mem_copy(&push, d.push, PushConstantsDesc::size);  // host struct: copied, any alignment
		if (push.reserved0) return STATUS_UNSUPPORTED;
		if (push.size < 4 || push.size > MAX_PUSH_BYTES || push.size % 4) return STATUS_INVALID_ARG;
		if (push.d3d_space > 63 || push.d3d_register > 63) return STATUS_INVALID_ARG;
	}
	// Sets first (small), so the binding total is known before the host's binding arrays are read.
	LayoutSet[MAX_LAYOUT_SETS] sets;
	uint total;
	if (d.set_count) pal::mem_copy(&sets, d.sets, (usz)d.set_count * LayoutSet::size);
	for (uint i = 0; i < d.set_count; i++)
	{
		LayoutSet* s = &sets[i];
		if (s.flags || s.reserved0) return STATUS_UNSUPPORTED;  // SET_FLAG_UPDATE_AFTER_BIND reserved (F11)
		if (s.set >= MAX_LAYOUT_SETS || s.binding_count > MAX_SET_BINDINGS) return STATUS_INVALID_ARG;
		if (s.binding_count && !s.bindings) return STATUS_INVALID_ARG;
		for (uint j = 0; j < i; j++) if (sets[j].set == s.set) return STATUS_INVALID_ARG;
		total += s.binding_count;
	}
	inst.lock.lock();
	defer inst.lock.unlock();
	Slot* dev;
	status = inst.device_slot(device, &dev);
	if (status) return status;
	LayoutObj* l = inst.obj_alloc(LayoutObj::size + (usz)total * LayoutBinding::size, LayoutObj::alignment);
	if (!l) return STATUS_OUT_OF_MEMORY;
	LayoutBinding* tail = (LayoutBinding*)((char*)l + LayoutObj::size);
	l.push = push;
	l.set_count = d.set_count;
	l.binding_total = total;
	uint at;
	for (uint i = 0; i < d.set_count; i++)
	{
		LayoutSet* s = &l.sets[i];
		*s = sets[i];
		LayoutBinding* src = s.bindings;
		s.bindings = tail + at;
		if (s.binding_count) pal::mem_copy(s.bindings, src, (usz)s.binding_count * LayoutBinding::size);
		at += s.binding_count;
		for (uint j = 0; j < s.binding_count; j++)
		{
			LayoutBinding* b = &s.bindings[j];
			status = binding_check(b);
			if (!status)
			{
				for (uint k = 0; k < j; k++) if (s.bindings[k].binding == b.binding) status = STATUS_INVALID_ARG;
			}
			// The D3D12 push slot must not be a declared (set, binding) (lane S rule; checked on every backend).
			if (!status && push.size && s.set == push.d3d_space && b.binding == push.d3d_register)
			{
				status = STATUS_INVALID_ARG;
			}
			if (status)
			{
				pal::mem_free(&inst.alloc, l);
				return status;
			}
		}
	}
	uint dwords = layout_root_dwords(l);
	if (dwords > MAX_ROOT_DWORDS)
	{
		TextBuf t;
		t.put("rhift: pipeline layout needs ");
		t.put_uint(dwords);
		t.put(" root DWORDs (portable budget 64): UNSUPPORTED");
		inst.log.line(LOG_WARNING, t.view());
		pal::mem_free(&inst.alloc, l);
		return STATUS_UNSUPPORTED;
	}
	ulong h = inst.table.alloc(TYPE_PIPELINE_LAYOUT, handle::index_of(device.v));
	if (!h)
	{
		pal::mem_free(&inst.alloc, l);
		return STATUS_OUT_OF_MEMORY;
	}
	uint index = handle::index_of(h);
	PipelineLayoutDesc v = { .size = PipelineLayoutDesc::size, .push = push.size ? &l.push : null, .sets = &l.sets,
		.set_count = l.set_count };
	status = backend_layout_create(inst, dev, &v, &l.native);
	if (status)
	{
		pal::mem_free(&inst.alloc, l);
		inst.table.release(index);
		return status;
	}
	l.refs = 1;
	inst.table.slots[index].data = (ulong)(uptr)l;
	out.v = h;
	return STATUS_OK;
}

fn int pipeline_layout_destroy(Instance* inst, Device device, PipelineLayout layout)
{
	if (!instance_ok(inst)) return STATUS_INVALID_ARG;
	inst.lock.lock();
	defer inst.lock.unlock();
	Slot* s;
	int status = inst.owned_slot(device, layout.v, TYPE_PIPELINE_LAYOUT, &s);
	if (status) return status;
	device_drain(inst, s.owner);
	resource_free(inst, s);
	inst.table.release(handle::index_of(layout.v));
	return STATUS_OK;
}

<*
 Drop one reference; the last one frees the backend layout + the core object. Caller holds the instance mutex.
*>
fn void layout_unref(Instance* inst, LayoutObj* l)
{
	if (--l.refs) return;
	backend_layout_destroy(inst, l.native);
	pal::mem_free(&inst.alloc, l);
}

// ---- graphics pipelines ----

<*
 Container check for the instance backend (rhift.h): D3D12 DXBC, Vulkan SPIR-V, NONE either. Bounds-checked reads
 only (size already in 1 .. MAX_SHADER_BLOB_BYTES), byte-wise: a host blob has no alignment (H.1 A1).
*>
fn bool blob_container_ok(uint backend, char* p, ulong size) @private
{
	bool dxbc = size >= DXBC_HEADER_BYTES && bytes::load_u32_le(p) == DXBC_MAGIC;
	bool spirv = size >= SPIRV_HEADER_BYTES && !(size % 4) && bytes::load_u32_le(p) == SPIRV_MAGIC;
	switch (backend)
	{
		case BACKEND_D3D12: if (!dxbc) return false;
		case BACKEND_VULKAN: return spirv;
		default: if (!dxbc) return spirv;
	}
	// DXBC: signed (nonzero digest; unsigned DXIL is refused by the runtime), header size == blob size, chunk offset
	// table + every chunk header (8 B) + chunk body inside the blob.
	bool signed;
	for (uint i = 4; i < 20; i++) if (p[i]) signed = true;
	if (!signed || bytes::load_u32_le(p + 24) != size) return false;
	ulong chunks = bytes::load_u32_le(p + 28);
	if (chunks > (size - DXBC_HEADER_BYTES) / 4) return false;
	for (ulong i = 0; i < chunks; i++)
	{
		ulong off = bytes::load_u32_le(p + DXBC_HEADER_BYTES + i * 4);
		if (off < DXBC_HEADER_BYTES + chunks * 4 || off > size - 8) return false;
		ulong body = bytes::load_u32_le(p + off + 4);
		if (body > size - 8 - off) return false;
	}
	return true;
}

<*
 Bounded NUL-terminated host string → `dst` (cap bytes incl. NUL). INVALID_ARG: NULL, empty, or no NUL in cap.
*>
fn int string_copy(char* src, char* dst, uint cap) @private
{
	if (!src) return STATUS_INVALID_ARG;
	for (uint i = 0; i < cap; i++)
	{
		dst[i] = src[i];
		if (!src[i]) return i ? STATUS_OK : STATUS_INVALID_ARG;
	}
	return STATUS_INVALID_ARG;
}

<*
 Shader blob (a copy of the host's) + its entry copied into `entry` (MAX_SHADER_ENTRY_BYTES); `blob.entry` repointed.
 `optional`: all-zero blob = absent (`*present` false).
*>
fn int blob_check(Instance* inst, ShaderBlob* blob, char* entry, bool optional, bool* present) @private
{
	*present = false;
	if (optional && !blob.bytes && !blob.byte_size && !blob.entry) return STATUS_OK;
	if (!blob.bytes || !blob.byte_size || blob.byte_size > MAX_SHADER_BLOB_BYTES) return STATUS_INVALID_ARG;
	int status = string_copy(blob.entry, entry, MAX_SHADER_ENTRY_BYTES);
	if (status) return status;
	blob.entry = entry;
	if (!blob_container_ok(inst.backend, blob.bytes, blob.byte_size)) return STATUS_INVALID_ARG;
	*present = true;
	return STATUS_OK;
}

<*
 `blob.bytes` not 4-aligned → repointed at a 4-aligned heap copy (`*copy`, caller frees); else `*copy` null.
*>
fn int blob_aligned(Instance* inst, ShaderBlob* blob, void** copy) @private
{
	*copy = null;
	if (!blob.bytes || !((uptr)blob.bytes & 3)) return STATUS_OK;
	void* p = pal::mem_alloc(&inst.alloc, (usz)blob.byte_size, 4) ?? null;
	if (!p) return STATUS_OUT_OF_MEMORY;
	pal::mem_copy(p, blob.bytes, (usz)blob.byte_size);
	blob.bytes = p;
	*copy = p;
	return STATUS_OK;
}

<*
 D3D12 semantic name: identifier, no trailing digit (the index is semantic_index).
*>
fn bool semantic_ok(char* s) @private
{
	usz n;
	for (; s[n]; n++)
	{
		char c = s[n];
		bool alpha = (c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z') || c == '_';
		if (!alpha && (!n || c < '0' || c > '9')) return false;
	}
	return n && (s[n - 1] < '0' || s[n - 1] > '9');
}

fn int graphics_pipeline_create(Instance* inst, Device device, GraphicsPipelineDesc* desc, Pipeline* out)
{
	if (!out) return STATUS_INVALID_ARG;
	*out = {};
	if (!instance_ok(inst)) return STATUS_INVALID_ARG;
	GraphicsPipelineDesc d;
	int status = read_desc(desc, GraphicsPipelineDesc::size, GraphicsPipelineDesc::size, &d);
	if (status) return status;
	if (d.flags || d.reserved0) return STATUS_UNSUPPORTED;
	char[MAX_SHADER_ENTRY_BYTES] vs_entry;
	char[MAX_SHADER_ENTRY_BYTES] fs_entry;
	bool present;
	status = blob_check(inst, &d.vertex, &vs_entry, false, &present);
	if (status) return status;
	status = blob_check(inst, &d.fragment, &fs_entry, true, &present);
	if (status) return status;
	// Vertex input: counts bound before the arrays are read, then copies.
	if (d.stream_count > MAX_VERTEX_STREAMS || d.attr_count > MAX_VERTEX_ATTRS) return STATUS_INVALID_ARG;
	if ((d.stream_count && !d.streams) || (d.attr_count && !d.attrs)) return STATUS_INVALID_ARG;
	VertexStream[MAX_VERTEX_STREAMS] streams;
	VertexAttr[MAX_VERTEX_ATTRS] attrs;
	char[MAX_SEMANTIC_BYTES][MAX_VERTEX_ATTRS] semantics;
	if (d.stream_count) pal::mem_copy(&streams, d.streams, (usz)d.stream_count * VertexStream::size);
	if (d.attr_count) pal::mem_copy(&attrs, d.attrs, (usz)d.attr_count * VertexAttr::size);
	for (uint i = 0; i < d.stream_count; i++)
	{
		if (streams[i].reserved0) return STATUS_UNSUPPORTED;
		if (streams[i].stride > MAX_VERTEX_STRIDE || streams[i].per_instance > 1) return STATUS_INVALID_ARG;
	}
	for (uint i = 0; i < d.attr_count; i++)
	{
		VertexAttr* a = &attrs[i];
		if (a.reserved0) return STATUS_UNSUPPORTED;
		if (a.location >= MAX_VERTEX_ATTRS || a.stream >= d.stream_count) return STATUS_INVALID_ARG;
		for (uint j = 0; j < i; j++) if (attrs[j].location == a.location) return STATUS_INVALID_ARG;
		uint bytes = vertex_format_bytes(a.format);
		if (!bytes || a.offset % 4) return STATUS_INVALID_ARG;
		uint stride = streams[a.stream].stride;
		uint limit = stride ? stride : MAX_VERTEX_STRIDE;
		if (a.offset > limit || bytes > limit - a.offset) return STATUS_INVALID_ARG;
		status = string_copy(a.semantic, &semantics[i], MAX_SEMANTIC_BYTES);
		if (status) return status;
		if (!semantic_ok(&semantics[i])) return STATUS_INVALID_ARG;
		a.semantic = &semantics[i];
	}
	if (d.topology > TOPOLOGY_POINT_LIST || d.cull_mode > CULL_BACK || d.front_face > FRONT_FACE_CW ||
		d.fill_mode > FILL_WIREFRAME) return STATUS_INVALID_ARG;
	if (d.color_count > MAX_COLOR_TARGETS) return STATUS_INVALID_ARG;
	for (uint i = 0; i < MAX_COLOR_TARGETS; i++)
	{
		ColorTarget* c = &d.colors[i];
		if (i >= d.color_count)
		{
			if (c.reserved0) return STATUS_UNSUPPORTED;  // reserved -> UNSUPPORTED on every entry (H.2b)
			if (c.format || c.blend || c.src_color || c.dst_color || c.color_op || c.src_alpha || c.dst_alpha ||
				c.alpha_op || c.write_disable) return STATUS_INVALID_ARG;
			continue;
		}
		status = color_target_check(c);
		if (status) return status;
	}
	if (d.depth_format > FORMAT_LAST) return STATUS_INVALID_ARG;
	if (d.depth_format || d.sample_count > 1) return STATUS_UNSUPPORTED;  // depth + MSAA: T1
	d.streams = &streams;
	d.attrs = &attrs;
	inst.lock.lock();
	defer inst.lock.unlock();
	Slot* ls;
	status = inst.owned_slot(device, d.layout.v, TYPE_PIPELINE_LAYOUT, &ls);
	if (status) return status;
	Slot* dev;
	inst.device_slot(device, &dev);
	LayoutObj* l = (LayoutObj*)(uptr)ls.data;
	ulong h = inst.table.alloc(TYPE_PIPELINE, handle::index_of(device.v));
	if (!h) return STATUS_OUT_OF_MEMORY;
	uint index = handle::index_of(h);
	PipelineObj* p = inst.obj_alloc(PipelineObj::size, PipelineObj::alignment);
	if (!p)
	{
		inst.table.release(index);
		return STATUS_OUT_OF_MEMORY;
	}
	p.topology = d.topology;
	p.color_count = d.color_count;
	for (uint i = 0; i < d.color_count; i++) p.color_formats[i] = d.colors[i].format;
	p.stream_count = d.stream_count;
	for (uint i = 0; i < d.stream_count; i++)
	{
		p.strides[i] = streams[i].stride;
		if (streams[i].per_instance) p.per_instance |= 1u << i;
	}
	for (uint i = 0; i < d.attr_count; i++)
	{
		uint end = attrs[i].offset + vertex_format_bytes(attrs[i].format);  // <= MAX_VERTEX_STRIDE (checked above)
		if (end > p.stream_ends[attrs[i].stream]) p.stream_ends[attrs[i].stream] = end;
	}
	// A misaligned host blob reaches the driver as a 4-aligned copy (Vulkan pCode is uint32_t*; H.1 A1).
	void* vs_copy;
	void* fs_copy;
	status = blob_aligned(inst, &d.vertex, &vs_copy);
	if (!status) status = blob_aligned(inst, &d.fragment, &fs_copy);
	if (!status) status = backend_pipeline_create(inst, dev, l.native, &d, &p.native);
	if (vs_copy) pal::mem_free(&inst.alloc, vs_copy);
	if (fs_copy) pal::mem_free(&inst.alloc, fs_copy);
	if (status)
	{
		pal::mem_free(&inst.alloc, p);
		inst.table.release(index);
		return status;
	}
	p.layout = l;
	l.refs++;
	inst.table.slots[index].data = (ulong)(uptr)p;
	out.v = h;
	return STATUS_OK;
}

fn int pipeline_destroy(Instance* inst, Device device, Pipeline pipeline)
{
	if (!instance_ok(inst)) return STATUS_INVALID_ARG;
	inst.lock.lock();
	defer inst.lock.unlock();
	Slot* s;
	int status = inst.owned_slot(device, pipeline.v, TYPE_PIPELINE, &s);
	if (status) return status;
	device_drain(inst, s.owner);
	resource_free(inst, s);
	inst.table.release(handle::index_of(pipeline.v));
	return STATUS_OK;
}

<*
 Free a pipeline's backend object + core object and drop its layout reference. Caller holds the instance mutex.
*>
fn void pipeline_free(Instance* inst, PipelineObj* p)
{
	backend_pipeline_destroy(inst, p.native);
	LayoutObj* l = p.layout;
	pal::mem_free(&inst.alloc, p);
	if (l) layout_unref(inst, l);
}
