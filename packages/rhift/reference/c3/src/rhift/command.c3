// Command pools + lists + recording (M1 1.8 P) and barriers (1.9 P). A pool (slot type TYPE_COMMAND_POOL, owner =
// device, thread = creating thread, data = PoolObj) owns up to max_lists entries (ListObj, made lazily, each with
// its own backend list: on D3D12 one allocator + one graphics list, so an entry is reusable as soon as its own serial
// completed). A list handle (TYPE_COMMAND_LIST, data = its ListObj) lives from command_list_begin until submit /
// destroy; submit consumes it (M1-OC6: one-shot) and parks the entry PENDING on (queue, serial).
// Every entry here runs under the instance mutex (core objects are freed only under it), and the list keeps HANDLES,
// never core-object pointers: each command re-resolves what it needs, and submit re-checks every object the list
// referenced (refs) so a host destroy between record and submit is STALE_HANDLE, never a dangling native pointer.
// That scan is skipped when no handle was released since the list began (Table.epoch, M2 2.4c destroy-epoch).
// Host arrays / structs are copied first, then validated; only the copies reach the backend.
module rhift;
import rhift::pal, rhift::core::handle;

const uint ENTRY_UNUSED = 0;     // no backend list yet
const uint ENTRY_IDLE = 1;       // backend list made, reusable now
const uint ENTRY_RECORDING = 2;  // handle live
const uint ENTRY_ENDED = 3;      // handle live, closed
const uint ENTRY_PENDING = 4;    // submitted: reusable once (queue, serial) completed
const uint ENTRY_DEAD = 5;       // backend submit failed: native list rebuilt once (queue, serial) completed (H.1 A7)

const uint POOL_LISTS_LIMIT = 1024;     // caps max_pool_lists (RhiftCommandPoolDesc.max_lists bound)
const uint LIST_OBJECTS_LIMIT = 65536;  // caps max_list_objects (RhiftCommandPoolDesc.max_list_objects bound)

const float VIEWPORT_MIN = -32768.0f;  // D3D12 viewport bounds (D3D12_VIEWPORT_BOUNDS_MIN / MAX)
const float VIEWPORT_MAX = 32767.0f;
const float VIEWPORT_MAX_EXTENT = 16384.0f;  // H.2b OC2: width / height cap = RHIFT_T0_MIN_TEXTURE_2D (every backend)

struct VertexBind
{
	ulong buffer;  // handle, 0 = unbound
	ulong offset;
}

struct ListObj
{
	PoolObj* pool;
	uint state;          // ENTRY_*
	uint handle_index;   // slot index while RECORDING / ENDED
	Slot* queue;         // PENDING: queue slot (device singleton, lives until the device teardown)
	ulong serial;
	void* native;
	bool rendering;
	bool vb_dirty;
	uint color_count;
	uint[MAX_COLOR_TARGETS] color_formats;
	ulong pipeline;      // handle, 0 = none
	VertexBind[MAX_VERTEX_STREAMS] vbs;
	ulong[MAX_LAYOUT_SETS] groups;  // bind group handle per set number, 0 = none (bind.c3)
	uint groups_dirty;              // bit per set number: emit before the next draw
	uint[MAX_LAYOUT_SETS * MAX_DYNAMIC_OFFSETS] dyn_offsets;  // per set: its group's dynamic offsets
	ulong epoch;         // Table.epoch at begin: submit skips the ref scan while it is unchanged
	bool force_scan;     // a bound group named a dead object at bind time: submit scans anyway
	uint ref_count;
	uint ref_cap;        // = pool max_list_objects
	ulong* refs;         // distinct handles the recorded commands use (ref_cap, trailing the ListObj allocation)
}

struct PoolObj
{
	uint queue_type;
	uint max_lists;
	uint max_list_objects;
	ListObj** entries;   // max_lists, trailing the PoolObj allocation
}

// ---- pools ----

fn int command_pool_create(Instance* inst, Device device, CommandPoolDesc* desc, CommandPool* out)
{
	if (!out) return STATUS_INVALID_ARG;
	*out = {};
	if (!instance_ok(inst)) return STATUS_INVALID_ARG;
	CommandPoolDesc d;
	int status = read_desc(desc, CommandPoolDesc::size, CommandPoolDesc::size, &d);
	if (status) return status;
	// Host counts bounded at the trust boundary, before any size arithmetic.
	if (d.max_lists > POOL_LISTS_LIMIT || d.max_list_objects > LIST_OBJECTS_LIMIT) return STATUS_INVALID_ARG;
	if (d.queue_type > QUEUE_COPY) return STATUS_INVALID_ARG;
	if (d.flags) return STATUS_UNSUPPORTED;
	uint queue_type = d.queue_type;
	if (queue_type != QUEUE_GRAPHICS) return STATUS_UNSUPPORTED;  // T0: graphics queue only
	uint max_lists = d.max_lists ? d.max_lists : MAX_POOL_LISTS;
	uint max_list_objects = d.max_list_objects ? d.max_list_objects : MAX_LIST_OBJECTS;
	// Recording-thread identity = PAL token, not the OS id (reused after thread exit; H.1 A5). 0 = OS TLS failed.
	ulong token = pal::thread_token();
	if (!token) return STATUS_OUT_OF_MEMORY;
	inst.lock.lock();
	defer inst.lock.unlock();
	Slot* dev;
	status = inst.device_slot(device, &dev);
	if (status) return status;
	status = backend_pool_check(inst, dev, queue_type);
	if (status) return status;
	ulong h = inst.table.alloc(TYPE_COMMAND_POOL, handle::index_of(device.v));
	if (!h) return STATUS_OUT_OF_MEMORY;
	uint index = handle::index_of(h);
	PoolObj* p = inst.obj_alloc(PoolObj::size + (usz)max_lists * uptr::size, PoolObj::alignment);
	if (!p)
	{
		inst.table.release(index);
		return STATUS_OUT_OF_MEMORY;
	}
	p.queue_type = queue_type;
	p.max_lists = max_lists;
	p.max_list_objects = max_list_objects;
	p.entries = (ListObj**)((char*)p + PoolObj::size);
	Slot* s = &inst.table.slots[index];
	s.thread = token;
	s.data = (ulong)(uptr)p;
	out.v = h;
	return STATUS_OK;
}

fn int command_pool_destroy(Instance* inst, Device device, CommandPool pool)
{
	if (!instance_ok(inst)) return STATUS_INVALID_ARG;
	inst.lock.lock();
	defer inst.lock.unlock();
	Slot* s;
	int status = inst.owned_slot(device, pool.v, TYPE_COMMAND_POOL, &s);
	if (status) return status;
	device_drain(inst, s.owner);
	PoolObj* p = (PoolObj*)(uptr)s.data;
	for (uint i = 0; i < p.max_lists; i++)
	{
		ListObj* e = p.entries[i];
		if (e && (e.state == ENTRY_RECORDING || e.state == ENTRY_ENDED)) inst.table.release(e.handle_index, true);
	}
	resource_free(inst, s);
	inst.table.release(handle::index_of(pool.v));
	return STATUS_OK;
}

<*
 Free a pool's entries (backend lists first) and the pool object. Caller holds the instance mutex, the device is
 drained, and the pool's live list handles are released (or go with the device teardown sweep).
*>
fn void pool_free(Instance* inst, PoolObj* p)
{
	for (uint i = 0; i < p.max_lists; i++)
	{
		ListObj* e = p.entries[i];
		if (!e) continue;
		if (e.native) backend_list_destroy(inst, e.native);
		pal::mem_free(&inst.alloc, e);
	}
	pal::mem_free(&inst.alloc, p);
}

// ---- lists ----

fn int command_list_begin(Instance* inst, CommandPool pool, CommandListDesc* desc, CommandList* out)
{
	if (!out) return STATUS_INVALID_ARG;
	*out = {};
	if (!instance_ok(inst)) return STATUS_INVALID_ARG;
	CommandListDesc d;
	int status = read_desc(desc, CommandListDesc::size, CommandListDesc::size, &d);
	if (status) return status;
	if (d.flags) return STATUS_UNSUPPORTED;
	inst.lock.lock();
	defer inst.lock.unlock();
	Slot* ps;
	status = check_status(inst.table.lookup(pool.v, TYPE_COMMAND_POOL, &ps));
	if (status) return status;
	if (ps.thread != pal::thread_token()) return STATUS_WRONG_THREAD;  // stored token never 0: a failed (0) one refuses
	PoolObj* p = (PoolObj*)(uptr)ps.data;
	// Entry: an idle one, else a pending one whose serial completed, else a fresh one, else a dead one whose serial
	// completed (its native list is rebuilt: a failed submit leaves it in no known state).
	int pick = -1;
	for (uint i = 0; i < p.max_lists && pick < 0; i++)
	{
		if (p.entries[i] && p.entries[i].state == ENTRY_IDLE) pick = (int)i;
	}
	for (uint i = 0; i < p.max_lists && pick < 0; i++)
	{
		ListObj* e = p.entries[i];
		if (!e || e.state != ENTRY_PENDING) continue;
		ulong done;
		if (!backend_queue_completed(inst, e.queue, &done) && done >= e.serial) pick = (int)i;
	}
	for (uint i = 0; i < p.max_lists && pick < 0; i++)
	{
		if (!p.entries[i] || p.entries[i].state == ENTRY_UNUSED) pick = (int)i;
	}
	for (uint i = 0; i < p.max_lists && pick < 0; i++)
	{
		ListObj* e = p.entries[i];
		if (!e || e.state != ENTRY_DEAD) continue;
		ulong done;
		if (backend_queue_completed(inst, e.queue, &done) || done < e.serial) continue;
		if (e.native) backend_list_destroy(inst, e.native);
		e.native = null;
		e.state = ENTRY_UNUSED;
		pick = (int)i;
	}
	if (pick < 0)
	{
		inst.log.line(LOG_WARNING, "rhift: command pool has max_lists lists recording or in flight");
		return STATUS_OUT_OF_MEMORY;
	}
	ListObj* e = p.entries[pick];
	if (!e)
	{
		e = inst.obj_alloc(ListObj::size + (usz)p.max_list_objects * ulong::size, ListObj::alignment);
		if (!e) return STATUS_OUT_OF_MEMORY;
		e.pool = p;
		e.ref_cap = p.max_list_objects;
		e.refs = (ulong*)((char*)e + ListObj::size);
		p.entries[pick] = e;
	}
	Slot* dev = &inst.table.slots[ps.owner];
	if (!e.native)
	{
		status = backend_list_create(inst, dev, p.queue_type, &e.native);
		if (status) return status;
	}
	else
	{
		status = backend_list_reset(inst, e.native);
		if (status) return status;
	}
	ulong h = inst.table.alloc(TYPE_COMMAND_LIST, ps.owner);
	if (!h)
	{
		e.state = ENTRY_IDLE;  // reset + open: the next begin resets it again
		return STATUS_OUT_OF_MEMORY;
	}
	void* native = e.native;
	pal::mem_set(e, 0, ListObj::size);  // header only: the trailing refs need no clearing (ref_count 0)
	e.pool = p;
	e.native = native;
	e.ref_cap = p.max_list_objects;
	e.refs = (ulong*)((char*)e + ListObj::size);
	e.epoch = inst.table.epoch;
	e.state = ENTRY_RECORDING;
	e.handle_index = handle::index_of(h);
	Slot* s = &inst.table.slots[e.handle_index];
	s.thread = ps.thread;
	s.data = (ulong)(uptr)e;
	out.v = h;
	return STATUS_OK;
}

<*
 Recording list for `list` (caller holds the instance mutex): live, this thread's, still recording.
*>
fn int Instance.recording(&self, CommandList list, ListObj** out, Slot** slot = null)
{
	*out = null;
	Slot* s;
	int status = check_status(self.table.lookup(list.v, TYPE_COMMAND_LIST, &s));
	if (status) return status;
	if (s.thread != pal::thread_token()) return STATUS_WRONG_THREAD;
	ListObj* e = (ListObj*)(uptr)s.data;
	if (e.state != ENTRY_RECORDING) return STATUS_INVALID_ARG;
	*out = e;
	if (slot) *slot = s;
	return STATUS_OK;
}

fn int command_list_end(Instance* inst, CommandList list)
{
	if (!instance_ok(inst)) return STATUS_INVALID_ARG;
	inst.lock.lock();
	defer inst.lock.unlock();
	ListObj* e;
	int status = inst.recording(list, &e);
	if (status) return status;
	if (e.rendering) return STATUS_INVALID_ARG;
	status = backend_list_close(inst, e.native);
	if (status) return status;
	e.state = ENTRY_ENDED;
	return STATUS_OK;
}

fn int command_list_destroy(Instance* inst, Device device, CommandList list)
{
	if (!instance_ok(inst)) return STATUS_INVALID_ARG;
	inst.lock.lock();
	defer inst.lock.unlock();
	Slot* s;
	int status = inst.owned_slot(device, list.v, TYPE_COMMAND_LIST, &s);
	if (status) return status;
	ListObj* e = (ListObj*)(uptr)s.data;
	e.state = ENTRY_IDLE;  // never submitted: the backend list may still be open; the next begin resets it
	inst.table.release(handle::index_of(list.v), true);
	return STATUS_OK;
}

<*
 Remember `h` as used by the list (submit re-checks it). More than the pool's max_list_objects distinct ->
 OUT_OF_MEMORY. Linear dedupe (Hardening: a hash set for large max_list_objects).
*>
fn int ListObj.use(&self, ulong h)
{
	for (uint i = 0; i < self.ref_count; i++) if (self.refs[i] == h) return STATUS_OK;
	if (self.ref_count >= self.ref_cap) return STATUS_OUT_OF_MEMORY;
	self.refs[self.ref_count++] = h;
	return STATUS_OK;
}

<*
 Live slot of `type` for `h` owned by the device `owner` (slot index), else its status (other device -> WRONG_DEVICE).
*>
fn int Instance.list_object(&self, uint owner, ulong h, ushort type, Slot** out)
{
	int status = check_status(self.table.lookup(h, type, out));
	if (status) return status;
	if ((*out).owner != owner)
	{
		*out = null;
		return STATUS_WRONG_DEVICE;
	}
	return STATUS_OK;
}

fn uint list_owner(Instance* inst, ListObj* e) @inline @private => inst.table.slots[e.handle_index].owner;

<*
 Bytes per texel of a (known) color format.
*>
fn uint texel_bytes(uint format)
{
	switch (format)
	{
		case FORMAT_R8_UNORM: return 1;
		case FORMAT_RG8_UNORM: return 2;
		case FORMAT_RGBA16_FLOAT: return 8;
		case FORMAT_RGBA32_FLOAT: return 16;
		default: return 4;
	}
}

// ---- rendering ----

fn int cmd_begin_rendering(Instance* inst, CommandList list, RenderingDesc* desc)
{
	if (!instance_ok(inst)) return STATUS_INVALID_ARG;
	RenderingDesc d;
	int status = read_desc(desc, RenderingDesc::size, RenderingDesc::size, &d);
	if (status) return status;
	if (d.flags || d.reserved0) return STATUS_UNSUPPORTED;
	if (d.color_count > MAX_COLOR_TARGETS || (d.color_count && !d.colors)) return STATUS_INVALID_ARG;
	if (!d.color_count) return STATUS_UNSUPPORTED;  // attachment-less / depth-only passes: T1 (depth)
	ColorAttachment[MAX_COLOR_TARGETS] colors;
	pal::mem_copy(&colors, d.colors, (usz)d.color_count * ColorAttachment::size);  // host array: any alignment
	if (!d.area.width || !d.area.height) return STATUS_INVALID_ARG;
	for (uint i = 0; i < d.color_count; i++)
	{
		ColorAttachment* c = &colors[i];
		if (c.reserved0 || c.reserved1) return STATUS_UNSUPPORTED;
		if (c.load_op > LOAD_OP_DONT_CARE || c.store_op > STORE_OP_DONT_CARE) return STATUS_INVALID_ARG;
		for (uint j = 0; j < i; j++) if (colors[j].view.v == c.view.v) return STATUS_INVALID_ARG;
	}
	inst.lock.lock();
	defer inst.lock.unlock();
	ListObj* e;
	status = inst.recording(list, &e);
	if (status) return status;
	if (e.rendering) return STATUS_INVALID_ARG;
	uint owner = list_owner(inst, e);
	void*[MAX_COLOR_TARGETS] views;
	uint[MAX_COLOR_TARGETS] formats;
	uint[MAX_COLOR_TARGETS] textures;
	for (uint i = 0; i < d.color_count; i++)
	{
		Slot* vs;
		status = inst.list_object(owner, colors[i].view.v, TYPE_TEXTURE_VIEW, &vs);
		if (status) return status;
		ViewObj* v = (ViewObj*)(uptr)vs.data;
		TextureObj* t = (TextureObj*)(uptr)inst.table.slots[v.texture].data;
		if (!(t.usage & TEXTURE_USAGE_COLOR_ATTACHMENT)) return STATUS_INVALID_ARG;
		for (uint j = 0; j < i; j++) if (textures[j] == v.texture) return STATUS_INVALID_ARG;  // two views, one texture
		uint w = t.width >> v.mip_base;
		uint h = t.height >> v.mip_base;
		if (!w) w = 1;
		if (!h) h = 1;
		if ((ulong)d.area.x + d.area.width > w || (ulong)d.area.y + d.area.height > h) return STATUS_INVALID_ARG;
		views[i] = v.native;
		formats[i] = v.format;
		textures[i] = v.texture;
	}
	for (uint i = 0; i < d.color_count; i++)
	{
		status = e.use(colors[i].view.v);
		if (status) return status;
		clear_canon(formats[i], &colors[i].clear);
	}
	backend_cmd_begin_rendering(inst, e.native, &views, &colors, d.color_count, &d.area);
	e.rendering = true;
	e.color_count = d.color_count;
	e.color_formats = {};
	for (uint i = 0; i < d.color_count; i++) e.color_formats[i] = formats[i];
	return STATUS_OK;
}

fn int cmd_end_rendering(Instance* inst, CommandList list)
{
	if (!instance_ok(inst)) return STATUS_INVALID_ARG;
	inst.lock.lock();
	defer inst.lock.unlock();
	ListObj* e;
	int status = inst.recording(list, &e);
	if (status) return status;
	if (!e.rendering) return STATUS_INVALID_ARG;
	backend_cmd_end_rendering(inst, e.native);
	e.rendering = false;
	return STATUS_OK;
}

fn int cmd_set_pipeline(Instance* inst, CommandList list, Pipeline pipeline)
{
	if (!instance_ok(inst)) return STATUS_INVALID_ARG;
	inst.lock.lock();
	defer inst.lock.unlock();
	ListObj* e;
	int status = inst.recording(list, &e);
	if (status) return status;
	Slot* s;
	status = inst.list_object(list_owner(inst, e), pipeline.v, TYPE_PIPELINE, &s);
	if (status) return status;
	status = e.use(pipeline.v);
	if (status) return status;
	backend_cmd_set_pipeline(inst, e.native, ((PipelineObj*)(uptr)s.data).native);
	e.pipeline = pipeline.v;
	e.vb_dirty = true;  // strides come from the pipeline
	e.groups_dirty = (1u << MAX_LAYOUT_SETS) - 1;  // a new root signature / layout: re-emit every bound set
	return STATUS_OK;
}

fn bool viewport_coord_ok(float v) @inline @private => v >= VIEWPORT_MIN && v <= VIEWPORT_MAX;  // false for NaN

fn int cmd_set_viewport(Instance* inst, CommandList list, Viewport* viewport)
{
	if (!instance_ok(inst) || !viewport) return STATUS_INVALID_ARG;
	Viewport v;
	pal::mem_copy(&v, viewport, Viewport::size);
	// Every comparison is false for NaN, so NaN / inf fail here.
	if (!viewport_coord_ok(v.x) || !viewport_coord_ok(v.y) || !(v.width > 0.0f) || !(v.height > 0.0f) ||
		!(v.width <= VIEWPORT_MAX_EXTENT) || !(v.height <= VIEWPORT_MAX_EXTENT) ||
		!viewport_coord_ok(v.x + v.width) || !viewport_coord_ok(v.y + v.height)) return STATUS_INVALID_ARG;
	if (!(v.min_depth >= 0.0f && v.min_depth <= v.max_depth && v.max_depth <= 1.0f)) return STATUS_INVALID_ARG;
	inst.lock.lock();
	defer inst.lock.unlock();
	ListObj* e;
	int status = inst.recording(list, &e);
	if (status) return status;
	if (!e.rendering) return STATUS_INVALID_ARG;
	backend_cmd_set_viewport(inst, e.native, &v);
	return STATUS_OK;
}

fn int cmd_set_scissor(Instance* inst, CommandList list, Rect2D* scissor)
{
	if (!instance_ok(inst) || !scissor) return STATUS_INVALID_ARG;
	Rect2D r;
	pal::mem_copy(&r, scissor, Rect2D::size);
	if ((ulong)r.x + r.width > int::max || (ulong)r.y + r.height > int::max) return STATUS_INVALID_ARG;
	inst.lock.lock();
	defer inst.lock.unlock();
	ListObj* e;
	int status = inst.recording(list, &e);
	if (status) return status;
	if (!e.rendering) return STATUS_INVALID_ARG;
	backend_cmd_set_scissor(inst, e.native, &r);
	return STATUS_OK;
}

fn int cmd_bind_vertex_buffers(Instance* inst, CommandList list, uint first, uint count, Buffer* buffers,
	ulong* offsets)
{
	if (!instance_ok(inst)) return STATUS_INVALID_ARG;
	if ((ulong)first + count > MAX_VERTEX_STREAMS) return STATUS_INVALID_ARG;
	if (count && (!buffers || !offsets)) return STATUS_INVALID_ARG;
	VertexBind[MAX_VERTEX_STREAMS] binds;
	Buffer[MAX_VERTEX_STREAMS] bufs;
	ulong[MAX_VERTEX_STREAMS] offs;
	if (count)
	{
		pal::mem_copy(&bufs, buffers, (usz)count * Buffer::size);
		pal::mem_copy(&offs, offsets, (usz)count * ulong::size);
	}
	for (uint i = 0; i < count; i++) binds[i] = { .buffer = bufs[i].v, .offset = offs[i] };
	inst.lock.lock();
	defer inst.lock.unlock();
	ListObj* e;
	int status = inst.recording(list, &e);
	if (status) return status;
	uint owner = list_owner(inst, e);
	for (uint i = 0; i < count; i++)
	{
		Slot* s;
		status = inst.list_object(owner, binds[i].buffer, TYPE_BUFFER, &s);
		if (status) return status;
		BufferObj* b = (BufferObj*)(uptr)s.data;
		if (!(b.usage & BUFFER_USAGE_VERTEX) || binds[i].offset >= b.byte_size) return STATUS_INVALID_ARG;
	}
	for (uint i = 0; i < count; i++)
	{
		status = e.use(binds[i].buffer);
		if (status) return status;
	}
	for (uint i = 0; i < count; i++) e.vbs[first + i] = binds[i];
	if (count) e.vb_dirty = true;
	return STATUS_OK;
}

<*
 The list's current pipeline (re-resolved: the host may have destroyed it since cmd_set_pipeline).
*>
fn int Instance.list_pipeline(&self, ListObj* e, PipelineObj** out)
{
	*out = null;
	if (!e.pipeline) return STATUS_INVALID_ARG;
	Slot* s;
	int status = check_status(self.table.lookup(e.pipeline, TYPE_PIPELINE, &s));
	if (status) return status;
	*out = (PipelineObj*)(uptr)s.data;
	return STATUS_OK;
}

fn int cmd_push_constants(Instance* inst, CommandList list, uint offset, uint size, void* bytes)
{
	if (!instance_ok(inst)) return STATUS_INVALID_ARG;
	if (!size || !bytes || offset % 4 || size % 4) return STATUS_INVALID_ARG;
	inst.lock.lock();
	defer inst.lock.unlock();
	ListObj* e;
	int status = inst.recording(list, &e);
	if (status) return status;
	PipelineObj* p;
	status = inst.list_pipeline(e, &p);
	if (status) return status;
	uint push = p.layout.push.size;
	if (offset > push || size > push - offset) return STATUS_INVALID_ARG;
	backend_cmd_push_constants(inst, e.native, p.native, offset, size, bytes);
	return STATUS_OK;
}

fn int cmd_draw(Instance* inst, CommandList list, uint vertex_count, uint instance_count, uint first_vertex,
	uint first_instance)
{
	if (!instance_ok(inst)) return STATUS_INVALID_ARG;
	if ((ulong)first_vertex + vertex_count > uint::max || (ulong)first_instance + instance_count > uint::max)
	{
		return STATUS_INVALID_ARG;
	}
	inst.lock.lock();
	defer inst.lock.unlock();
	ListObj* e;
	int status = inst.recording(list, &e);
	if (status) return status;
	if (!e.rendering) return STATUS_INVALID_ARG;
	PipelineObj* p;
	status = inst.list_pipeline(e, &p);
	if (status) return status;
	if (p.color_count != e.color_count) return STATUS_INVALID_ARG;
	for (uint i = 0; i < p.color_count; i++) if (p.color_formats[i] != e.color_formats[i]) return STATUS_INVALID_ARG;
	// Every pipeline stream bound, with enough bytes for the last element it reads.
	VertexBinding[MAX_VERTEX_STREAMS] vbs;
	uint owner = list_owner(inst, e);
	for (uint i = 0; i < p.stream_count; i++)
	{
		Slot* s;
		if (!e.vbs[i].buffer) return STATUS_INVALID_ARG;
		status = inst.list_object(owner, e.vbs[i].buffer, TYPE_BUFFER, &s);
		if (status) return status;
		BufferObj* b = (BufferObj*)(uptr)s.data;
		ulong avail = b.byte_size - e.vbs[i].offset;  // offset < size (bind)
		bool per_instance = ((p.per_instance >> i) & 1) != 0;
		ulong n = per_instance ? (ulong)first_instance + instance_count : (ulong)first_vertex + vertex_count;
		uint end = p.stream_ends[i];
		if (end && vertex_count && instance_count && (n - 1) * p.strides[i] + end > avail) return STATUS_INVALID_ARG;
		vbs[i] = { .buffer = b.native, .offset = e.vbs[i].offset, .size = avail, .stride = p.strides[i] };
	}
	status = list_groups_check(inst, e, p);
	if (status) return status;
	if (!vertex_count || !instance_count) return STATUS_OK;
	list_groups_emit(inst, e, p);
	backend_cmd_draw(inst, e.native, &vbs, e.vb_dirty ? p.stream_count : 0, vertex_count, instance_count,
		first_vertex, first_instance);
	e.vb_dirty = false;
	return STATUS_OK;
}

// ---- copies ----

<*
 Shared buffer <-> texture copy check + record: `to_texture` = buffer -> texture (texture COPY_DST, buffer COPY_SRC),
 else texture -> buffer (texture COPY_SRC, buffer COPY_DST). Same rules both ways, in the order rhift.h states at
 RhiftBufferTextureCopy. The host struct is read once (read_desc snapshot) before any check.
*>
fn int copy_buffer_texture(Instance* inst, CommandList list, BufferTextureCopy* desc, bool to_texture) @private
{
	if (!instance_ok(inst)) return STATUS_INVALID_ARG;
	BufferTextureCopy c;
	int status = read_desc(desc, BufferTextureCopy::size, BufferTextureCopy::size, &c);
	if (status) return status;
	if (c.flags || c.aspect) return STATUS_UNSUPPORTED;
	inst.lock.lock();
	defer inst.lock.unlock();
	ListObj* e;
	status = inst.recording(list, &e);
	if (status) return status;
	if (e.rendering) return STATUS_INVALID_ARG;
	uint owner = list_owner(inst, e);
	Slot* ts;
	status = inst.list_object(owner, c.texture.v, TYPE_TEXTURE, &ts);
	if (status) return status;
	Slot* bs;
	status = inst.list_object(owner, c.buffer.v, TYPE_BUFFER, &bs);
	if (status) return status;
	TextureObj* t = (TextureObj*)(uptr)ts.data;
	BufferObj* b = (BufferObj*)(uptr)bs.data;
	uint t_usage = to_texture ? TEXTURE_USAGE_COPY_DST : TEXTURE_USAGE_COPY_SRC;
	uint b_usage = to_texture ? BUFFER_USAGE_COPY_SRC : BUFFER_USAGE_COPY_DST;
	if (!(t.usage & t_usage) || !(b.usage & b_usage)) return STATUS_INVALID_ARG;
	if (c.mip >= t.mips) return STATUS_INVALID_ARG;
	// Mip extent (P textures: 2D, one layer, depth 1).
	ulong mw = (ulong)(t.width >> c.mip);
	ulong mh = (ulong)(t.height >> c.mip);
	if (!mw) mw = 1;
	if (!mh) mh = 1;
	ulong md = 1;
	ulong layers = 1;
	// 0 = to the edge / last layer; an origin at or past the edge resolves to 0 (empty -> INVALID_ARG).
	ulong w = c.width ? c.width : (c.x < mw ? mw - c.x : 0);
	ulong h = c.height ? c.height : (c.y < mh ? mh - c.y : 0);
	ulong d = c.depth ? c.depth : (c.z < md ? md - c.z : 0);
	ulong lc = c.layer_count ? c.layer_count : (c.layer_base < layers ? layers - c.layer_base : 0);
	if (!w || !h || !d || !lc) return STATUS_INVALID_ARG;
	if (c.rows_per_layer && c.rows_per_layer < h) return STATUS_INVALID_ARG;
	ulong rows = c.rows_per_layer ? c.rows_per_layer : h;
	uint texel = texel_bytes(t.format);
	ulong row_bytes = w * texel;  // w <= 2^32, texel <= 16: no wrap
	// footprint = pitch * rows * (slices - 1) + pitch * (h - 1) + row bytes, every step checked against 2^64.
	ulong slices = lc * d;        // both < 2^32: no wrap
	ulong layer_bytes = (ulong)c.row_pitch * rows;  // both < 2^32: no wrap
	ulong last_rows = (ulong)c.row_pitch * (h - 1); // both < 2^32: no wrap
	if (slices > 1 && layer_bytes > ulong::max / (slices - 1)) return STATUS_INVALID_ARG;
	ulong footprint = layer_bytes * (slices - 1);
	if (last_rows > ulong::max - footprint) return STATUS_INVALID_ARG;
	footprint += last_rows;
	if (row_bytes > ulong::max - footprint) return STATUS_INVALID_ARG;
	footprint += row_bytes;
	if (lc > 1 || d > 1) return STATUS_UNSUPPORTED;
	if ((ulong)c.layer_base + lc > layers || (ulong)c.z + d > md || (ulong)c.x + w > mw || (ulong)c.y + h > mh)
	{
		return STATUS_INVALID_ARG;
	}
	DeviceCaps caps;
	backend_device_caps(inst, &inst.table.slots[owner], &caps);
	if (!caps.copy_row_pitch_align || !caps.copy_offset_align) return STATUS_INTERNAL;
	// + the texel-size multiple rule rhift.h states next to the caps (Vulkan reports optimal hints, possibly 1;
	// its bufferRowLength is in texels): a no-op where the aligns are already multiples (D3D12 256 / 512).
	if (c.row_pitch % caps.copy_row_pitch_align || c.offset % caps.copy_offset_align || c.row_pitch < row_bytes
		|| c.row_pitch % texel || c.offset % texel)
	{
		return STATUS_INVALID_ARG;
	}
	// offset + footprint <= size, never wrapping: each term against what is left.
	if (c.offset > b.byte_size || footprint > b.byte_size - c.offset) return STATUS_INVALID_ARG;
	status = e.use(c.texture.v);
	if (status) return status;
	status = e.use(c.buffer.v);
	if (status) return status;
	// P backends take mip + one 2D rect (layer 0, z 0, one slice): exactly what passed the checks above.
	Rect2D r = { .x = c.x, .y = c.y, .width = (uint)w, .height = (uint)h };
	if (to_texture)
	{
		backend_cmd_copy_buffer_to_texture(inst, e.native, b.native, c.offset, c.row_pitch, t.native, t.format, c.mip,
			&r);
	}
	else
	{
		backend_cmd_copy_texture_to_buffer(inst, e.native, t.native, t.format, c.mip, &r, b.native, c.offset,
			c.row_pitch);
	}
	return STATUS_OK;
}

fn int cmd_copy_texture_to_buffer(Instance* inst, CommandList list, BufferTextureCopy* copy)
	=> copy_buffer_texture(inst, list, copy, false);

fn int cmd_copy_buffer_to_texture(Instance* inst, CommandList list, BufferTextureCopy* copy)
	=> copy_buffer_texture(inst, list, copy, true);

fn int cmd_copy_buffer(Instance* inst, CommandList list, Buffer src, ulong src_offset, Buffer dst, ulong dst_offset,
	ulong size)
{
	if (!instance_ok(inst)) return STATUS_INVALID_ARG;
	if (!size || size % 4 || src_offset % 4 || dst_offset % 4 || src.v == dst.v) return STATUS_INVALID_ARG;
	inst.lock.lock();
	defer inst.lock.unlock();
	ListObj* e;
	int status = inst.recording(list, &e);
	if (status) return status;
	if (e.rendering) return STATUS_INVALID_ARG;
	uint owner = list_owner(inst, e);
	Slot* ss;
	status = inst.list_object(owner, src.v, TYPE_BUFFER, &ss);
	if (status) return status;
	Slot* ds;
	status = inst.list_object(owner, dst.v, TYPE_BUFFER, &ds);
	if (status) return status;
	BufferObj* s = (BufferObj*)(uptr)ss.data;
	BufferObj* d = (BufferObj*)(uptr)ds.data;
	if (!(s.usage & BUFFER_USAGE_COPY_SRC) || !(d.usage & BUFFER_USAGE_COPY_DST)) return STATUS_INVALID_ARG;
	if (src_offset > s.byte_size || size > s.byte_size - src_offset) return STATUS_INVALID_ARG;
	if (dst_offset > d.byte_size || size > d.byte_size - dst_offset) return STATUS_INVALID_ARG;
	status = e.use(src.v);
	if (status) return status;
	status = e.use(dst.v);
	if (status) return status;
	backend_cmd_copy_buffer(inst, e.native, s.native, src_offset, d.native, dst_offset, size);
	return STATUS_OK;
}

// ---- barriers (1.9 P) ----

const uint ACCESS_TEXTURE_ONLY = ACCESS_BIT_SAMPLED | ACCESS_BIT_COLOR_ATTACHMENT | ACCESS_BIT_PRESENT;
const uint ACCESS_BUFFER_ONLY = ACCESS_BIT_VERTEX_INPUT | ACCESS_BIT_INDEX | ACCESS_BIT_UNIFORM | ACCESS_BIT_INDIRECT |
	ACCESS_BIT_HOST_READ;
const uint ACCESS_DEPTH = ACCESS_BIT_DEPTH_READ | ACCESS_BIT_DEPTH_WRITE;
const uint ACCESS_STORAGE = ACCESS_BIT_STORAGE_READ | ACCESS_BIT_STORAGE_WRITE;
const uint ACCESS_WRITES = ACCESS_BIT_STORAGE_WRITE | ACCESS_BIT_COLOR_ATTACHMENT | ACCESS_BIT_COPY_DST;

<*
 One side of a barrier (`access`, unknown bits / DEPTH already refused) on a texture (`usage` its TEXTURE_USAGE_*) or a
 buffer (`usage` BUFFER_USAGE_*, `memory`). INVALID_ARG per the RhiftBarrier rules.
*>
fn int access_check(uint access, bool texture, uint usage, uint memory) @private
{
	if (!access) return STATUS_OK;
	// A write bit stands alone (STORAGE_READ + STORAGE_WRITE = one storage access).
	uint writes = access & ACCESS_WRITES;
	if (writes)
	{
		uint others = access & ~writes;
		if (writes & (writes - 1)) return STATUS_INVALID_ARG;
		if (others && (writes != ACCESS_BIT_STORAGE_WRITE || others != ACCESS_BIT_STORAGE_READ)) return STATUS_INVALID_ARG;
	}
	if (texture)
	{
		if (access & ACCESS_BUFFER_ONLY) return STATUS_INVALID_ARG;
		// One image layout per side: exactly one group.
		uint groups = access & ~ACCESS_STORAGE;
		if (access & ACCESS_STORAGE) groups |= 1u << 31;
		if (groups & (groups - 1)) return STATUS_INVALID_ARG;
		if (access & ACCESS_STORAGE) return STATUS_INVALID_ARG;  // no STORAGE texture usage in T0
		if (access & (ACCESS_BIT_COLOR_ATTACHMENT | ACCESS_BIT_PRESENT) && !(usage & TEXTURE_USAGE_COLOR_ATTACHMENT)) return STATUS_INVALID_ARG;
		if (access & ACCESS_BIT_SAMPLED && !(usage & TEXTURE_USAGE_SAMPLED)) return STATUS_INVALID_ARG;
		if (access & ACCESS_BIT_COPY_SRC && !(usage & TEXTURE_USAGE_COPY_SRC)) return STATUS_INVALID_ARG;
		if (access & ACCESS_BIT_COPY_DST && !(usage & TEXTURE_USAGE_COPY_DST)) return STATUS_INVALID_ARG;
		return STATUS_OK;
	}
	if (access & ACCESS_TEXTURE_ONLY) return STATUS_INVALID_ARG;
	if (access & ACCESS_BIT_VERTEX_INPUT && !(usage & BUFFER_USAGE_VERTEX)) return STATUS_INVALID_ARG;
	if (access & ACCESS_BIT_INDEX && !(usage & BUFFER_USAGE_INDEX)) return STATUS_INVALID_ARG;
	if (access & ACCESS_BIT_UNIFORM && !(usage & BUFFER_USAGE_UNIFORM)) return STATUS_INVALID_ARG;
	if (access & ACCESS_STORAGE && !(usage & BUFFER_USAGE_STORAGE)) return STATUS_INVALID_ARG;
	if (access & ACCESS_BIT_INDIRECT && !(usage & BUFFER_USAGE_INDIRECT)) return STATUS_INVALID_ARG;
	if (access & ACCESS_BIT_COPY_SRC && !(usage & BUFFER_USAGE_COPY_SRC)) return STATUS_INVALID_ARG;
	if (access & ACCESS_BIT_COPY_DST && !(usage & BUFFER_USAGE_COPY_DST)) return STATUS_INVALID_ARG;
	if (access & ACCESS_BIT_HOST_READ && memory != MEMORY_READBACK) return STATUS_INVALID_ARG;
	return STATUS_OK;
}

// F7: what a list of each queue type may name in a barrier (COPY lists: no shader stages at all).
const uint ACCESS_NOT_COMPUTE = ACCESS_BIT_COLOR_ATTACHMENT | ACCESS_DEPTH | ACCESS_BIT_VERTEX_INPUT | ACCESS_BIT_INDEX
	| ACCESS_BIT_PRESENT;
const uint ACCESS_COPY_QUEUE = ACCESS_BIT_COPY_SRC | ACCESS_BIT_COPY_DST | ACCESS_BIT_HOST_READ;
const uint BARRIER_FLAGS_KNOWN = BARRIER_FLAG_DISCARD | BARRIER_FLAG_QUEUE_RELEASE | BARRIER_FLAG_QUEUE_ACQUIRE;
const uint BARRIER_FLAGS_QUEUE = BARRIER_FLAG_QUEUE_RELEASE | BARRIER_FLAG_QUEUE_ACQUIRE;

<*
 F7 per-queue-type rules for one barrier (unknown bits already refused) recorded on a list of `queue_type`; INVALID_ARG
 on a bit that queue type cannot do. Then stage 0 resolves to the queue type's shader stages (GRAPHICS keeps 0: the
 backends' every-graphics-stage default).
*>
fn int queue_type_check(uint queue_type, Barrier* b) @private
{
	uint access = b.access_before | b.access_after;
	uint stages = b.stages_before | b.stages_after;
	switch (queue_type)
	{
		case QUEUE_COMPUTE:
			if (access & ACCESS_NOT_COMPUTE || stages & (STAGE_VERTEX | STAGE_FRAGMENT)) return STATUS_INVALID_ARG;
			if (!b.stages_before) b.stages_before = STAGE_COMPUTE;
			if (!b.stages_after) b.stages_after = STAGE_COMPUTE;
		case QUEUE_COPY:
			if (access & ~ACCESS_COPY_QUEUE || stages) return STATUS_INVALID_ARG;
		default:
	}
	return STATUS_OK;
}

<*
 The B4 / F5 fields of one barrier (reserved0 and unknown flags already refused): malformed combinations INVALID_ARG,
 then the not-yet-supported ones UNSUPPORTED (aspect / split_id: M3; queue ownership: M4).
*>
fn int barrier_ext_check(uint queue_type, Barrier* b) @private
{
	uint q = b.flags & BARRIER_FLAGS_QUEUE;
	if (q == BARRIER_FLAGS_QUEUE) return STATUS_INVALID_ARG;
	if (!q && (b.queue_before || b.queue_after)) return STATUS_INVALID_ARG;
	if (q)
	{
		if (b.queue_before > QUEUE_COPY || b.queue_after > QUEUE_COPY || b.queue_before == b.queue_after)
		{
			return STATUS_INVALID_ARG;
		}
		if (q == BARRIER_FLAG_QUEUE_RELEASE && b.queue_before != queue_type) return STATUS_INVALID_ARG;
		if (q == BARRIER_FLAG_QUEUE_ACQUIRE && b.queue_after != queue_type) return STATUS_INVALID_ARG;
	}
	if (b.aspect && b.kind != BARRIER_KIND_TEXTURE) return STATUS_INVALID_ARG;
	if (b.aspect || b.split_id || q) return STATUS_UNSUPPORTED;
	return STATUS_OK;
}

fn int cmd_barrier(Instance* inst, CommandList list, Barrier* barriers, uint count)
{
	if (!instance_ok(inst)) return STATUS_INVALID_ARG;
	if (count > MAX_BARRIERS || (count && !barriers)) return STATUS_INVALID_ARG;
	inst.lock.lock();
	defer inst.lock.unlock();
	ListObj* e;
	int status = inst.recording(list, &e);
	if (status) return status;
	if (e.rendering) return STATUS_INVALID_ARG;
	if (!count) return STATUS_OK;
	// Heap scratch (no big stack frame): the host array is copied once, validated, then resolved.
	usz bytes = (usz)count * (Barrier::size + BarrierItem::size);
	char* scratch = pal::mem_alloc(&inst.alloc, bytes, 8) ?? null;
	if (!scratch) return STATUS_OUT_OF_MEMORY;
	defer pal::mem_free(&inst.alloc, scratch);
	Barrier* copy = (Barrier*)scratch;
	BarrierItem* items = (BarrierItem*)(scratch + (usz)count * Barrier::size);
	pal::mem_copy(copy, barriers, (usz)count * Barrier::size);
	uint owner = list_owner(inst, e);
	uint queue_type = e.pool.queue_type;
	for (uint i = 0; i < count; i++)
	{
		Barrier* b = &copy[i];
		if (b.reserved0 || b.flags & ~BARRIER_FLAGS_KNOWN) return STATUS_UNSUPPORTED;
		if (b.kind < BARRIER_KIND_TEXTURE || b.kind > BARRIER_KIND_GLOBAL) return STATUS_INVALID_ARG;
		status = barrier_ext_check(queue_type, b);
		if (status) return status;
		if ((b.access_before | b.access_after) & ~ACCESS_BITS_ALL || (b.stages_before | b.stages_after) & ~STAGES_ALL)
		{
			return STATUS_UNSUPPORTED;
		}
		if ((b.access_before | b.access_after) & ACCESS_DEPTH) return STATUS_UNSUPPORTED;  // T1
		status = queue_type_check(queue_type, b);
		if (status) return status;
		if (b.flags & BARRIER_FLAG_DISCARD && b.kind != BARRIER_KIND_TEXTURE) return STATUS_INVALID_ARG;
		BarrierItem* it = &items[i];
		*it = { .kind = b.kind, .flags = b.flags, .before = b.access_before, .after = b.access_after,
			.stages_before = b.stages_before, .stages_after = b.stages_after };
		switch (b.kind)
		{
			case BARRIER_KIND_TEXTURE:
				Slot* ts;
				status = inst.list_object(owner, b.handle, TYPE_TEXTURE, &ts);
				if (status) return status;
				TextureObj* t = (TextureObj*)(uptr)ts.data;
				if (b.mip_base >= t.mips || b.layer_base >= 1) return STATUS_INVALID_ARG;
				if (b.mip_count > t.mips - b.mip_base || b.layer_count > 1 - b.layer_base) return STATUS_INVALID_ARG;
				if (b.mip_base || (b.mip_count && b.mip_count != t.mips)) return STATUS_UNSUPPORTED;  // T0: whole
				if (!b.access_after) return STATUS_INVALID_ARG;
				// H.1 C12: PRESENT (Vulkan PRESENT_SRC_KHR) is a swapchain image state only.
				if (((b.access_before | b.access_after) & ACCESS_BIT_PRESENT) && !t.swapchain) return STATUS_INVALID_ARG;
				status = access_check(b.access_before, true, t.usage, 0);
				if (status) return status;
				status = access_check(b.access_after, true, t.usage, 0);
				if (status) return status;
				it.native = t.native;
			case BARRIER_KIND_BUFFER:
				Slot* bs;
				status = inst.list_object(owner, b.handle, TYPE_BUFFER, &bs);
				if (status) return status;
				if (b.mip_base || b.mip_count || b.layer_base || b.layer_count) return STATUS_INVALID_ARG;
				BufferObj* buf = (BufferObj*)(uptr)bs.data;
				status = access_check(b.access_before, false, buf.usage, buf.memory);
				if (status) return status;
				status = access_check(b.access_after, false, buf.usage, buf.memory);
				if (status) return status;
				it.native = buf.native;
				it.memory = buf.memory;
			default:  // GLOBAL
				if (b.handle || b.mip_base || b.mip_count || b.layer_base || b.layer_count) return STATUS_INVALID_ARG;
				if ((b.access_before | b.access_after) & ~ACCESS_STORAGE) return STATUS_UNSUPPORTED;  // T0
		}
	}
	for (uint i = 0; i < count; i++)
	{
		if (copy[i].kind == BARRIER_KIND_GLOBAL) continue;
		status = e.use(copy[i].handle);
		if (status) return status;
	}
	return backend_cmd_barrier(inst, e.native, items, count);
}

// ---- submit (queue.c3 queue_submit, with the instance mutex held) ----

<*
 Run `count` (1 .. MAX_SUBMIT_LISTS, array non-null: checked) lists on queue `q`: all validated first (nothing
 consumed on a refusal), then one backend submit (with the native `swapchains` the submit writes: Vulkan waits on
 their acquires + signals their presents); the lists are consumed either way after it (a failed backend submit
 leaves its entries DEAD: the GPU may or may not have seen them; command_list_begin rebuilds a DEAD entry once the
 queue's next serial completed, so failed submits never fill the pool).
*>
fn int submit_lists(Instance* inst, Slot* q, CommandList* lists, uint count, uint flags, void** swapchains,
	uint swapchain_count, ulong* out_serial)
{
	usz bytes = (usz)count * (ulong::size + 2 * uptr::size);
	char* scratch = pal::mem_alloc(&inst.alloc, bytes, 8) ?? null;
	if (!scratch) return STATUS_OUT_OF_MEMORY;
	defer pal::mem_free(&inst.alloc, scratch);
	ulong* handles = (ulong*)scratch;
	ListObj** objs = (ListObj**)(scratch + (usz)count * ulong::size);
	void** natives = (void**)(scratch + (usz)count * (ulong::size + uptr::size));
	pal::mem_copy(handles, lists, (usz)count * CommandList::size);  // host array: any alignment
	uint queue_type = q.state >> 8;
	for (uint i = 0; i < count; i++)
	{
		Slot* s;
		int status = check_status(inst.table.lookup(handles[i], TYPE_COMMAND_LIST, &s));
		if (status) return status;
		if (s.owner != q.owner) return STATUS_WRONG_DEVICE;
		ListObj* e = (ListObj*)(uptr)s.data;
		if (e.state != ENTRY_ENDED || e.pool.queue_type != queue_type) return STATUS_INVALID_ARG;
		for (uint j = 0; j < i; j++) if (handles[j] == handles[i]) return STATUS_INVALID_ARG;
		// Destroy-epoch: no handle released since the list began -> every ref is still the live object it was at
		// record time (each was resolved then), so the scan could only pass.
		bool scan = e.epoch != inst.table.epoch || e.force_scan;
		for (uint r = 0; scan && r < e.ref_count; r++)
		{
			ulong h = e.refs[r];
			Slot* rs;
			status = check_status(inst.table.lookup(h, (ushort)(h >> 48), &rs));
			if (status) return status;
			if (rs.type == TYPE_BIND_GROUP) status = group_alive(inst, (GroupObj*)(uptr)rs.data);  // what it names
			if (status) return status;
		}
		objs[i] = e;
		natives[i] = e.native;
	}
	int status = backend_queue_submit_lists(inst, q, flags, natives, count, swapchains, swapchain_count, out_serial);
	for (uint i = 0; i < count; i++)
	{
		ListObj* e = objs[i];
		inst.table.release(e.handle_index, true);
		e.state = status ? ENTRY_DEAD : ENTRY_PENDING;
		e.queue = q;
		// Failed: the GPU may have taken the list without a serial of its own; whatever it took runs before the queue's
		// next signal, so the entry is reusable once that serial completes.
		e.serial = status ? backend_queue_submitted(inst, q) + 1 : *out_serial;
	}
	return status;
}
