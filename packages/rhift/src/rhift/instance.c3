// Instance = the only RhiftInstance pointer + the one per-instance handle table (devices, buffers, command lists) +
// the backend's native instance (adapter snapshot) + the log sink.
// Its lifetime is a host contract (a destroyed instance pointer must not be reused); the magic word catches null,
// double destroy (until the memory is reused) and obvious garbage, not use-after-free.
module rhift;
import rhift::pal, rhift::core::handle;

const ulong INSTANCE_MAGIC = 0x3154_4649_4852_0049;  // "I\0RHIFT1"
const uint DEFAULT_MAX_OBJECTS = 4096;

struct Instance
{
	ulong magic;
	pal::Allocator alloc;
	pal::Mutex lock;     // table alloc / release + every create / destroy
	Table table;
	uint backend;
	uint flags;
	Log log;
	void* native;        // backend instance (backend.c3); null on NONE
}

fn bool instance_ok(Instance* inst) @inline => inst && inst.magic == INSTANCE_MAGIC;  // free fn: no implicit &self non-null contract

fn int instance_create(InstanceDesc* desc, Instance** out)
{
	if (!out) return STATUS_INVALID_ARG;
	*out = null;
	InstanceDesc d;
	int status = read_desc(desc, INSTANCE_DESC_MIN_SIZE, InstanceDesc::size, &d);
	if (status) return status;
	if (d.flags & ~INSTANCE_FLAGS_ALL) return STATUS_UNSUPPORTED;
	if (d.flags & INSTANCE_FLAGS_NEED_DEBUG && !(d.flags & INSTANCE_FLAG_DEBUG)) return STATUS_INVALID_ARG;
	if (!d.backend) return STATUS_INVALID_ARG;
	if (d.backend != BACKEND_NONE && d.backend != BACKEND_D3D12 && d.backend != BACKEND_VULKAN) return STATUS_UNSUPPORTED;
	if (!d.log_fn && d.log_user) return STATUS_INVALID_ARG;
	uint capacity = d.max_objects ? d.max_objects : DEFAULT_MAX_OBJECTS;
	if (capacity > handle::MAX_CAPACITY) return STATUS_INVALID_ARG;
	pal::Allocator a;
	if (!d.alloc_fn && !d.free_fn)
	{
		if (d.alloc_user) return STATUS_INVALID_ARG;
		a = pal::os_allocator();
	}
	else
	{
		if (!d.alloc_fn || !d.free_fn) return STATUS_INVALID_ARG;
		a = { .alloc_fn = d.alloc_fn, .free_fn = d.free_fn, .user = d.alloc_user };
	}
	Instance* inst = pal::mem_alloc(&a, Instance::size, Instance::alignment) ?? null;
	if (!inst) return STATUS_OUT_OF_MEMORY;
	pal::mem_set(inst, 0, Instance::size);
	inst.alloc = a;
	if (!inst.table.init(&inst.alloc, capacity))
	{
		pal::mem_free(&a, inst);
		return STATUS_OUT_OF_MEMORY;
	}
	inst.backend = d.backend;
	inst.flags = d.flags;
	inst.log = { .sink = d.log_fn, .user = d.log_user };
	status = backend_instance_open(d.backend, &inst.alloc, &inst.log, d.flags, &inst.native);
	if (status)
	{
		inst.table.free(&a);
		pal::mem_free(&a, inst);
		return status;
	}
	inst.lock.init();
	inst.magic = INSTANCE_MAGIC;
	*out = inst;
	return STATUS_OK;
}

fn int instance_destroy(Instance* inst)
{
	if (!instance_ok(inst)) return STATUS_INVALID_ARG;
	inst.magic = 0;
	// Every object still alive goes with the table; native devices (children first, queue.c3), then the native instance.
	for (uint i = 0; i < inst.table.high_water; i++)
	{
		if (inst.table.slots[i].type == TYPE_DEVICE) device_teardown(inst, i);
	}
	backend_instance_close(inst);
	pal::Allocator a = inst.alloc;
	inst.table.free(&a);
	inst.lock.destroy();
	pal::mem_free(&a, inst);
	return STATUS_OK;
}

fn int check_status(Check c) @inline
{
	switch (c)
	{
		case OK: return STATUS_OK;
		case NULL_HANDLE: return STATUS_INVALID_ARG;
		case WRONG_TYPE: return STATUS_INVALID_ARG;
		case STALE: return STATUS_STALE_HANDLE;
	}
}

// Device slot `thread` field (H.1 A2): calls in flight that run the backend without the instance mutex (low bits)
// + the DEVICE_DYING bit device_destroy sets while it waits for them. Read / written under the mutex only.
const ulong DEVICE_DYING = 1ul << 63;

<*
 Live device slot for `device`, else its status. A device being destroyed is already stale.
*>
fn int Instance.device_slot(&self, Device device, Slot** out)
{
	int status = check_status(self.table.lookup(device.v, TYPE_DEVICE, out));
	if (status) return status;
	if ((*out).thread & DEVICE_DYING)
	{
		*out = null;
		return STATUS_STALE_HANDLE;
	}
	return STATUS_OK;
}

<*
 Enter an unlocked call on `dev` (caller holds the instance mutex, `dev` live): device_destroy waits for the matching
 device_leave before it frees the device or any child.
*>
fn void Instance.device_enter(&self, Slot* dev) @inline => dev.thread++;

<*
 Leave the call device_enter began (takes the instance mutex).
*>
fn void Instance.device_leave(&self, Slot* dev)
{
	self.lock.lock();
	dev.thread--;
	self.lock.unlock();
}

<*
 owned_slot under the instance mutex, then device_enter on success (`dev` = the device slot to leave).
*>
fn int Instance.enter_owned(&self, Device device, ulong h, ushort type, Slot** out, Slot** dev)
{
	self.lock.lock();
	defer self.lock.unlock();
	int status = self.owned_slot(device, h, type, out);
	if (status) return status;
	*dev = &self.table.slots[handle::index_of(device.v)];
	self.device_enter(*dev);
	return STATUS_OK;
}

<*
 Live slot of `type` for `h` that belongs to `device` (checked first), else its status (other device's → WRONG_DEVICE).
*>
fn int Instance.owned_slot(&self, Device device, ulong h, ushort type, Slot** out)
{
	Slot* dev;
	int status = self.device_slot(device, &dev);
	if (status) return status;
	status = check_status(self.table.lookup(h, type, out));
	if (status) return status;
	if ((*out).owner != handle::index_of(device.v))
	{
		*out = null;
		return STATUS_WRONG_DEVICE;
	}
	return STATUS_OK;
}

fn int adapter_count(Instance* inst, uint* out)
{
	if (!out) return STATUS_INVALID_ARG;
	*out = 0;
	if (!instance_ok(inst)) return STATUS_INVALID_ARG;
	*out = backend_adapter_count(inst);
	return STATUS_OK;
}

fn int adapter_info(Instance* inst, uint index, AdapterInfo* out)
{
	uint host_size;
	int status = out_begin(out, &host_size);
	if (status) return status;
	if (!instance_ok(inst)) return STATUS_INVALID_ARG;
	if (index >= backend_adapter_count(inst)) return STATUS_INVALID_ARG;
	AdapterInfo info;  // zeroed
	inst.lock.lock();  // the backend may probe + cache on first call (D3D12 H0f)
	backend_adapter_info(inst, index, &info);
	inst.lock.unlock();
	info.name[info.name.len - 1] = 0;  // always NUL-terminated, whatever the backend wrote
	out_finish(out, host_size, &info, AdapterInfo::size);
	return STATUS_OK;
}
