// Samplers + bind groups (M1 1.7b P). A sampler = a validated SamplerDesc + its backend object. A bind group = the
// resources of one set of a pipeline layout (immutable): it references its layout (LayoutObj.refs) and keeps, per
// binding of the set (host order), the handle it names + the resolved byte range, so a draw / submit can re-check that
// every named object is still alive (STALE_HANDLE) without the list holding one reference per resource. Lists hold
// the bound group per set number (+ its dynamic offsets) and emit dirty sets right before a draw; cmd_set_pipeline
// marks every set dirty (D3D12 SetGraphicsRootSignature drops root bindings; Vulkan never relies on retention here).
// Dynamic offsets: ascending binding order on the ABI and on both backends (set_dynamic_order). Trust boundary: the
// desc + entry array are copied to the stack first. Entries run under the instance mutex; destroys drain (M1-OC7).
module rhift;
import rhift::pal, rhift::core::handle;

struct SamplerObj
{
	SamplerDesc desc;
	void* native;
}

<*
 One binding of a group (host order of the set's bindings): the named object's handle (0 = static sampler), the
 entry offset + resolved range, and (buffers) the buffer's byte size (bind-time dynamic offset bound).
*>
struct GroupItem
{
	ulong handle;
	ulong offset;
	ulong range;
	ulong byte_size;
}

// H.2e: dyn_items / D3D12 dyn_va hold MAX_DYNAMIC_OFFSETS; pipeline_layout_create caps a layout at MAX_ROOT_DWORDS with
// 2 DWORDs per dynamic uniform buffer, so a set never has more.
$assert MAX_ROOT_DWORDS / 2 <= MAX_DYNAMIC_OFFSETS;

struct GroupObj
{
	LayoutObj* layout;  // referenced (refs)
	uint set;           // set number
	uint set_index;     // host index of the set in the layout
	uint item_count;    // = the set's binding_count
	uint dyn_count;
	uint[MAX_DYNAMIC_OFFSETS] dyn_items;  // H.2e: <= 32 per set via the root budget (2 DWORDs each), asserted below  // item index per dynamic uniform buffer, ascending binding number
	void* native;
	// GroupItem[item_count] follows (GroupObj::size is a multiple of 8)
}

<*
 One validated entry for the backend, by host binding index of the set: backend object (buffer / view / sampler;
 null = static sampler) + byte range (buffers).
*>
struct BindItem
{
	void* native;
	ulong offset;
	ulong range;
}

fn GroupItem* GroupObj.items(&self) @inline => (GroupItem*)((char*)self + GroupObj::size);

<*
 Host indices of the dynamic-offset uniform buffers of `s` in ascending binding number → out (<= MAX_SET_BINDINGS);
 returns their count. The one order the ABI, the D3D12 root CBVs and Vulkan's pDynamicOffsets share.
*>
fn uint set_dynamic_order(LayoutSet* s, uint* out)
{
	uint n;
	for (uint b = 0; b <= MAX_BINDING_INDEX; b++)
	{
		for (uint j = 0; j < s.binding_count; j++)
		{
			LayoutBinding* x = &s.bindings[j];
			if (x.binding != b) continue;
			if (x.kind == BINDING_KIND_UNIFORM_BUFFER && (x.flags & BINDING_FLAG_DYNAMIC_OFFSET)) out[n++] = j;
		}
	}
	return n;
}

<*
 The layout's set with number `set`, else null.
*>
fn LayoutSet* layout_set(LayoutObj* l, uint set, uint* index = null)
{
	for (uint i = 0; i < l.set_count; i++)
	{
		if (l.sets[i].set != set) continue;
		if (index) *index = i;
		return &l.sets[i];
	}
	return null;
}

fn bool set_has_static_sampler(LayoutSet* s) @private
{
	for (uint j = 0; j < s.binding_count; j++) if (s.bindings[j].flags & BINDING_FLAG_STATIC_SAMPLER) return true;
	return false;
}

<*
 Does group `g` fit set `ls` of layout `l`? Same layout, or (no static samplers: Vulkan immutable samplers are
 per-layout objects) an identical binding list.
*>
fn bool group_fits(GroupObj* g, LayoutObj* l, LayoutSet* ls)
{
	if (g.set != ls.set) return false;
	if (g.layout == l) return true;
	LayoutSet* gs = &g.layout.sets[g.set_index];
	if (gs.binding_count != ls.binding_count) return false;
	if (set_has_static_sampler(gs) || set_has_static_sampler(ls)) return false;
	char* a = (char*)gs.bindings;
	char* b = (char*)ls.bindings;
	usz n = (usz)ls.binding_count * LayoutBinding::size;
	for (usz i = 0; i < n; i++) if (a[i] != b[i]) return false;
	return true;
}

<*
 Every object the group names still alive, else its status (STALE_HANDLE).
*>
fn int group_alive(Instance* inst, GroupObj* g)
{
	GroupItem* items = g.items();
	for (uint i = 0; i < g.item_count; i++)
	{
		ulong h = items[i].handle;
		if (!h) continue;
		Slot* s;
		int status = check_status(inst.table.lookup(h, (ushort)(h >> 48), &s));
		if (status) return status;
	}
	return STATUS_OK;
}

// ---- samplers ----

fn int sampler_create(Instance* inst, Device device, SamplerDesc* desc, Sampler* out)
{
	if (!out) return STATUS_INVALID_ARG;
	*out = {};
	if (!instance_ok(inst)) return STATUS_INVALID_ARG;
	SamplerDesc d;
	int status = read_desc(desc, SamplerDesc::size, SamplerDesc::size, &d);
	if (status) return status;
	if (d.flags) return STATUS_UNSUPPORTED;
	if (d.mag_filter > FILTER_LINEAR || d.min_filter > FILTER_LINEAR || d.mip_filter > FILTER_LINEAR)
	{
		return STATUS_INVALID_ARG;
	}
	if (d.address_u > ADDRESS_MIRROR || d.address_v > ADDRESS_MIRROR || d.address_w > ADDRESS_MIRROR)
	{
		return STATUS_INVALID_ARG;
	}
	inst.lock.lock();
	defer inst.lock.unlock();
	Slot* dev;
	status = inst.device_slot(device, &dev);
	if (status) return status;
	ulong h = inst.table.alloc(TYPE_SAMPLER, handle::index_of(device.v));
	if (!h) return STATUS_OUT_OF_MEMORY;
	uint index = handle::index_of(h);
	SamplerObj* o = inst.obj_alloc(SamplerObj::size, SamplerObj::alignment);
	if (!o)
	{
		inst.table.release(index);
		return STATUS_OUT_OF_MEMORY;
	}
	o.desc = d;
	status = backend_sampler_create(inst, dev, &o.desc, &o.native);
	if (status)
	{
		pal::mem_free(&inst.alloc, o);
		inst.table.release(index);
		return status;
	}
	inst.table.slots[index].data = (ulong)(uptr)o;
	out.v = h;
	return STATUS_OK;
}

fn int sampler_destroy(Instance* inst, Device device, Sampler sampler)
{
	if (!instance_ok(inst)) return STATUS_INVALID_ARG;
	inst.lock.lock();
	defer inst.lock.unlock();
	Slot* s;
	int status = inst.owned_slot(device, sampler.v, TYPE_SAMPLER, &s);
	if (status) return status;
	device_drain(inst, s.owner);
	resource_free(inst, s);
	inst.table.release(handle::index_of(sampler.v));
	return STATUS_OK;
}

// ---- bind groups ----

<*
 Resolve + check one buffer entry against binding `b` (rhift.h RhiftBindGroupDesc rules) → item / bitem.
*>
fn int buffer_entry(Instance* inst, Device device, LayoutBinding* b, BindEntry* e, DeviceCaps* caps, GroupItem* item,
	BindItem* bitem) @private
{
	Slot* s;
	int status = inst.owned_slot(device, e.handle, TYPE_BUFFER, &s);
	if (status) return status;
	BufferObj* buf = (BufferObj*)(uptr)s.data;
	bool uniform = b.kind == BINDING_KIND_UNIFORM_BUFFER;
	if (!(buf.usage & (uniform ? BUFFER_USAGE_UNIFORM : BUFFER_USAGE_STORAGE))) return STATUS_INVALID_ARG;
	uint unit = uniform ? 1 : (b.stride ? b.stride : 4);
	uint align = uniform ? caps.uniform_offset_align : caps.storage_offset_align;
	if (!align) return STATUS_INTERNAL;
	if (e.offset % align || e.offset % unit || e.offset >= buf.byte_size) return STATUS_INVALID_ARG;
	ulong avail = buf.byte_size - e.offset;
	if (uniform && (b.flags & BINDING_FLAG_DYNAMIC_OFFSET) && !e.range) return STATUS_INVALID_ARG;
	ulong range = e.range ? e.range : avail;
	// H.1 A8: a UNIFORM range 0 binds the first 64 KiB (the most a uniform binding can see), not the whole tail.
	if (uniform && !e.range && range > (ulong)MAX_UNIFORM_RANGE) range = MAX_UNIFORM_RANGE;
	if (range > avail || range % unit) return STATUS_INVALID_ARG;
	if (range > (uniform ? (ulong)MAX_UNIFORM_RANGE : (ulong)MAX_STORAGE_RANGE)) return STATUS_INVALID_ARG;
	*item = { .handle = e.handle, .offset = e.offset, .range = range, .byte_size = buf.byte_size };
	*bitem = { .native = buf.native, .offset = e.offset, .range = range };
	return STATUS_OK;
}

fn int bind_group_create(Instance* inst, Device device, BindGroupDesc* desc, BindGroup* out)
{
	if (!out) return STATUS_INVALID_ARG;
	*out = {};
	if (!instance_ok(inst)) return STATUS_INVALID_ARG;
	BindGroupDesc d;
	int status = read_desc(desc, BindGroupDesc::size, BindGroupDesc::size, &d);
	if (status) return status;
	if (d.flags || d.reserved0) return STATUS_UNSUPPORTED;
	if (d.entry_count > MAX_SET_BINDINGS || (d.entry_count && !d.entries)) return STATUS_INVALID_ARG;
	BindEntry[MAX_SET_BINDINGS] entries;
	if (d.entry_count) pal::mem_copy(&entries, d.entries, (usz)d.entry_count * BindEntry::size);
	for (uint k = 0; k < d.entry_count; k++)
	{
		BindEntry* e = &entries[k];
		if (e.array_index || e.reserved0 || e.reserved1) return STATUS_UNSUPPORTED;
	}
	inst.lock.lock();
	defer inst.lock.unlock();
	Slot* ls;
	status = inst.owned_slot(device, d.layout.v, TYPE_PIPELINE_LAYOUT, &ls);
	if (status) return status;
	Slot* dev = &inst.table.slots[ls.owner];
	LayoutObj* l = (LayoutObj*)(uptr)ls.data;
	uint set_index;
	LayoutSet* s = layout_set(l, d.set, &set_index);
	if (!s) return STATUS_INVALID_ARG;
	DeviceCaps caps;
	backend_device_caps(inst, dev, &caps);
	GroupItem[MAX_SET_BINDINGS] items;
	BindItem[MAX_SET_BINDINGS] bitems;
	ulong seen;
	for (uint k = 0; k < d.entry_count; k++)
	{
		BindEntry* e = &entries[k];
		int j = -1;
		for (uint x = 0; x < s.binding_count && j < 0; x++) if (s.bindings[x].binding == e.binding) j = (int)x;
		if (j < 0 || (seen >> j) & 1) return STATUS_INVALID_ARG;
		seen |= (ulong)1 << j;
		LayoutBinding* b = &s.bindings[j];
		switch (b.kind)
		{
			case BINDING_KIND_UNIFORM_BUFFER:
				status = buffer_entry(inst, device, b, e, &caps, &items[j], &bitems[j]);
				if (status) return status;
			case BINDING_KIND_STORAGE_BUFFER:
				if (b.access == ACCESS_READ_WRITE) return STATUS_UNSUPPORTED;  // T1 (B9)
				status = buffer_entry(inst, device, b, e, &caps, &items[j], &bitems[j]);
				if (status) return status;
			case BINDING_KIND_STORAGE_TEXTURE:
				return STATUS_UNSUPPORTED;  // T1
			case BINDING_KIND_TEXTURE:
				if (b.shape != SHAPE_2D) return STATUS_UNSUPPORTED;      // T0 textures are 2D
				if (b.texel != TEXEL_FLOAT && b.texel != TEXEL_HALF) return STATUS_INVALID_ARG;  // unorm / float formats
				if (e.offset || e.range) return STATUS_INVALID_ARG;
				Slot* vs;
				status = inst.owned_slot(device, e.handle, TYPE_TEXTURE_VIEW, &vs);
				if (status) return status;
				ViewObj* v = (ViewObj*)(uptr)vs.data;
				TextureObj* t = (TextureObj*)(uptr)inst.table.slots[v.texture].data;
				if (!(t.usage & TEXTURE_USAGE_SAMPLED)) return STATUS_INVALID_ARG;
				// The view's texel type must match the binding's (H.1 A4): the binding is FLOAT / HALF (checked above), so
				// an integer view format would be sampled as float. R32_UINT is the only integer T0 format.
				if (v.format == FORMAT_R32_UINT) return STATUS_INVALID_ARG;
				items[j] = { .handle = e.handle };
				bitems[j] = { .native = v.native };
			default:  // SAMPLER
				if (b.flags & BINDING_FLAG_STATIC_SAMPLER) return STATUS_INVALID_ARG;  // no entry for a static one
				if (e.offset || e.range) return STATUS_INVALID_ARG;
				Slot* ss;
				status = inst.owned_slot(device, e.handle, TYPE_SAMPLER, &ss);
				if (status) return status;
				items[j] = { .handle = e.handle };
				bitems[j] = { .native = ((SamplerObj*)(uptr)ss.data).native };
		}
	}
	for (uint j = 0; j < s.binding_count; j++)
	{
		if ((seen >> j) & 1) continue;
		if (!(s.bindings[j].flags & BINDING_FLAG_STATIC_SAMPLER)) return STATUS_INVALID_ARG;  // missing entry
		items[j] = {};
		bitems[j] = {};
	}
	ulong h = inst.table.alloc(TYPE_BIND_GROUP, ls.owner);
	if (!h) return STATUS_OUT_OF_MEMORY;
	uint index = handle::index_of(h);
	GroupObj* g = inst.obj_alloc(GroupObj::size + (usz)s.binding_count * GroupItem::size, GroupObj::alignment);
	if (!g)
	{
		inst.table.release(index);
		return STATUS_OUT_OF_MEMORY;
	}
	g.layout = l;
	g.set = d.set;
	g.set_index = set_index;
	g.item_count = s.binding_count;
	uint[MAX_SET_BINDINGS] order;
	g.dyn_count = set_dynamic_order(s, &order);
	for (uint k = 0; k < g.dyn_count; k++) g.dyn_items[k] = order[k];
	if (s.binding_count) pal::mem_copy(g.items(), &items, (usz)s.binding_count * GroupItem::size);
	status = backend_group_create(inst, dev, l.native, s, &bitems, &g.dyn_items, g.dyn_count, &g.native);
	if (status)
	{
		pal::mem_free(&inst.alloc, g);
		inst.table.release(index);
		return status;
	}
	l.refs++;
	inst.table.slots[index].data = (ulong)(uptr)g;
	out.v = h;
	return STATUS_OK;
}

fn int bind_group_destroy(Instance* inst, Device device, BindGroup group)
{
	if (!instance_ok(inst)) return STATUS_INVALID_ARG;
	inst.lock.lock();
	defer inst.lock.unlock();
	Slot* s;
	int status = inst.owned_slot(device, group.v, TYPE_BIND_GROUP, &s);
	if (status) return status;
	device_drain(inst, s.owner);
	resource_free(inst, s);
	inst.table.release(handle::index_of(group.v));
	return STATUS_OK;
}

<*
 Free a group's backend object, drop its layout reference, free the core object. Caller holds the instance mutex.
*>
fn void group_free(Instance* inst, GroupObj* g)
{
	backend_group_destroy(inst, g.native);
	layout_unref(inst, g.layout);
	pal::mem_free(&inst.alloc, g);
}

// ---- recording ----

fn int cmd_bind_group(Instance* inst, CommandList list, uint set, BindGroup group, uint dynamic_offset_count,
	uint* dynamic_offsets)
{
	if (!instance_ok(inst)) return STATUS_INVALID_ARG;
	if (set >= MAX_LAYOUT_SETS || dynamic_offset_count > MAX_DYNAMIC_OFFSETS) return STATUS_INVALID_ARG;
	if (dynamic_offset_count && !dynamic_offsets) return STATUS_INVALID_ARG;
	uint[MAX_DYNAMIC_OFFSETS] offsets;
	if (dynamic_offset_count) pal::mem_copy(&offsets, dynamic_offsets, (usz)dynamic_offset_count * uint::size);
	inst.lock.lock();
	defer inst.lock.unlock();
	ListObj* e;
	int status = inst.recording(list, &e);
	if (status) return status;
	PipelineObj* p;
	status = inst.list_pipeline(e, &p);
	if (status) return status;
	uint owner = list_owner(inst, e);
	Slot* gs;
	status = inst.list_object(owner, group.v, TYPE_BIND_GROUP, &gs);
	if (status) return status;
	GroupObj* g = (GroupObj*)(uptr)gs.data;
	LayoutSet* ls = layout_set(p.layout, set);
	if (!ls || !group_fits(g, p.layout, ls)) return STATUS_INVALID_ARG;
	if (dynamic_offset_count != g.dyn_count) return STATUS_INVALID_ARG;
	if (g.dyn_count)
	{
		DeviceCaps caps;
		backend_device_caps(inst, &inst.table.slots[owner], &caps);
		if (!caps.uniform_offset_align) return STATUS_INTERNAL;
		GroupItem* items = g.items();
		for (uint k = 0; k < g.dyn_count; k++)
		{
			GroupItem* it = &items[g.dyn_items[k]];
			ulong off = offsets[k];
			// entry offset + range <= size (create), so the headroom never wraps.
			if (off % caps.uniform_offset_align || off > it.byte_size - it.offset - it.range) return STATUS_INVALID_ARG;
		}
	}
	status = e.use(group.v);
	if (status) return status;
	if (group_alive(inst, g)) e.force_scan = true;  // names a dead object: submit must still refuse it
	e.groups[set] = group.v;
	for (uint k = 0; k < g.dyn_count; k++) e.dyn_offsets[set * MAX_DYNAMIC_OFFSETS + k] = offsets[k];
	e.groups_dirty |= 1u << set;
	return STATUS_OK;
}

<*
 Draw-time check (caller holds the mutex): every set of the pipeline's layout with bindings has a live group bound
 that fits it, every object those groups name is alive.
*>
fn int list_groups_check(Instance* inst, ListObj* e, PipelineObj* p)
{
	LayoutObj* l = p.layout;
	uint owner = list_owner(inst, e);
	for (uint i = 0; i < l.set_count; i++)
	{
		LayoutSet* ls = &l.sets[i];
		if (!ls.binding_count) continue;
		ulong h = e.groups[ls.set];
		if (!h) return STATUS_INVALID_ARG;
		Slot* gs;
		int status = inst.list_object(owner, h, TYPE_BIND_GROUP, &gs);
		if (status) return status;
		GroupObj* g = (GroupObj*)(uptr)gs.data;
		if (!group_fits(g, l, ls)) return STATUS_INVALID_ARG;
		status = group_alive(inst, g);
		if (status) return status;
	}
	return STATUS_OK;
}

<*
 Emit the dirty sets the pipeline declares (after list_groups_check passed), ascending set order.
*>
fn void list_groups_emit(Instance* inst, ListObj* e, PipelineObj* p)
{
	LayoutObj* l = p.layout;
	for (uint set = 0; set < MAX_LAYOUT_SETS; set++)
	{
		if (!((e.groups_dirty >> set) & 1)) continue;
		uint i;
		LayoutSet* ls = layout_set(l, set, &i);
		if (!ls || !ls.binding_count) continue;
		Slot* gs;
		if (check_status(inst.table.lookup(e.groups[set], TYPE_BIND_GROUP, &gs)) != STATUS_OK) continue;  // H.2e: defensive
		GroupObj* g = (GroupObj*)(uptr)gs.data;
		backend_cmd_bind_group(inst, e.native, p.native, set, i, g.native, &e.dyn_offsets[set * MAX_DYNAMIC_OFFSETS],
			g.dyn_count);
		e.groups_dirty &= ~(1u << set);
	}
}

<*
 H.2f (R150): the bind group budget rule both backends charge, so one desc hits the same limit everywhere. A group
 takes one descriptor_capacity slot per binding that is not a sampler and has no dynamic offset (D3D12: its view
 table; dynamic-offset buffers are root descriptors), at least one per group (so the live group cap, Vulkan's pool
 maxSets = descriptor_capacity, is the same on D3D12), and one sampler_capacity slot per dynamic sampler (static
 samplers live in the layout).
*>
fn uint group_view_slots(LayoutSet* s)
{
	uint n;
	for (uint j = 0; j < s.binding_count; j++)
	{
		LayoutBinding* b = &s.bindings[j];
		if (b.kind != BINDING_KIND_SAMPLER && !(b.flags & BINDING_FLAG_DYNAMIC_OFFSET)) n++;
	}
	return n ? n : 1;
}

fn uint group_sampler_slots(LayoutSet* s)
{
	uint n;
	for (uint j = 0; j < s.binding_count; j++)
	{
		LayoutBinding* b = &s.bindings[j];
		if (b.kind == BINDING_KIND_SAMPLER && !(b.flags & BINDING_FLAG_STATIC_SAMPLER)) n++;
	}
	return n;
}
