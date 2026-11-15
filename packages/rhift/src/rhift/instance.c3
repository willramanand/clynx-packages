// Instance = the only RhiftInstance pointer + the one per-instance handle table (devices, buffers, command lists).
// Its lifetime is a host contract (a destroyed instance pointer must not be reused); the magic word catches null,
// double destroy (until the memory is reused) and obvious garbage, not use-after-free.
module rhift;
import rhift::pal, rhift::core::handle, rhift::backend::none;

const ulong INSTANCE_MAGIC = 0x3154_4649_4852_0049;  // "I\0RHIFT1"
const uint DEFAULT_MAX_OBJECTS = 4096;

struct Instance
{
	ulong magic;
	pal::Allocator alloc;
	pal::Mutex lock;     // table alloc / release + every create / destroy
	Table table;
	uint backend;
}

fn bool instance_ok(Instance* inst) @inline => inst && inst.magic == INSTANCE_MAGIC;  // free fn: no implicit &self non-null contract

fn int instance_create(InstanceDesc* desc, Instance** out)
{
	if (!out) return STATUS_INVALID_ARG;
	*out = null;
	InstanceDesc d;
	int status = read_desc(desc, InstanceDesc::size, InstanceDesc::size, &d);
	if (status) return status;
	if (d.flags) return STATUS_UNSUPPORTED;
	if (!d.backend) return STATUS_INVALID_ARG;
	if (d.backend != BACKEND_NONE) return STATUS_UNSUPPORTED;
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
	inst.lock.init();
	inst.backend = d.backend;
	inst.magic = INSTANCE_MAGIC;
	*out = inst;
	return STATUS_OK;
}

fn int instance_destroy(Instance* inst)
{
	if (!instance_ok(inst)) return STATUS_INVALID_ARG;
	inst.magic = 0;
	// Every object still alive goes with the table (NONE backend holds nothing outside it).
	for (uint i = 0; i < inst.table.high_water; i++)
	{
		Slot* s = &inst.table.slots[i];
		if (s.type == TYPE_DEVICE) none::device_close(s);
	}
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

<*
 Live device slot for `device`, else its status.
*>
fn int Instance.device_slot(&self, Device device, Slot** out) @inline
	=> check_status(self.table.lookup(device.v, TYPE_DEVICE, out));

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
