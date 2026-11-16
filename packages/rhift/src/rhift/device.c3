// Device-scoped entries: device + caps (buffers / textures / views: resource.c3; pools + lists: command.c3).
// Creation / destruction under the instance mutex (thread-safe); queries read their slot unlocked (the table never
// moves).
module rhift;
import rhift::pal, rhift::core::handle;

fn int device_create(Instance* inst, DeviceDesc* desc, Device* out)
{
	if (!out) return STATUS_INVALID_ARG;
	*out = {};
	if (!instance_ok(inst)) return STATUS_INVALID_ARG;
	DeviceDesc d;
	int status = read_desc(desc, DEVICE_DESC_MIN_SIZE, DeviceDesc::size, &d);
	if (status) return status;
	if (d.flags & ~DEVICE_FLAGS_ALL || d.features || d.reserved0) return STATUS_UNSUPPORTED;
	uint frames = d.frames_in_flight ? d.frames_in_flight : 2;
	if (frames > 8) return STATUS_INVALID_ARG;
	if (d.mode != DEVICE_MODE_OWN) return d.mode == DEVICE_MODE_ADOPT ? STATUS_UNSUPPORTED : STATUS_INVALID_ARG;
	if (d.memory_strategy > MEMORY_STRATEGY_SUBALLOC) return STATUS_INVALID_ARG;
	if (d.memory_strategy != MEMORY_STRATEGY_COMMITTED || d.reserved1) return STATUS_UNSUPPORTED;  // SUBALLOC: later
	if (d.adapter_index >= backend_adapter_count(inst)) return STATUS_INVALID_ARG;
	uint descriptors = d.descriptor_capacity ? d.descriptor_capacity : DEFAULT_DESCRIPTOR_CAPACITY;
	uint samplers = d.sampler_capacity ? d.sampler_capacity : DEFAULT_SAMPLER_CAPACITY;
	if (descriptors > MAX_DESCRIPTOR_CAPACITY || samplers > MAX_SAMPLER_CAPACITY) return STATUS_INVALID_ARG;
	inst.lock.lock();
	defer inst.lock.unlock();
	ulong h = inst.table.alloc(TYPE_DEVICE, handle::NO_SLOT);
	if (!h) return STATUS_OUT_OF_MEMORY;
	Slot* s = &inst.table.slots[handle::index_of(h)];
	s.state = (ushort)frames;
	void* native;
	status = backend_device_open(inst, d.adapter_index, d.flags, &native);
	if (status)
	{
		inst.table.release(handle::index_of(h));
		return status;
	}
	s.data = (ulong)(uptr)native;
	status = backend_device_bind_open(inst, s, descriptors, samplers);  // bind group budget (1.7b)
	if (status)
	{
		backend_device_close(inst, s);
		inst.table.release(handle::index_of(h));
		return status;
	}
	out.v = h;
	return STATUS_OK;
}

fn int device_destroy(Instance* inst, Device device)
{
	if (!instance_ok(inst)) return STATUS_INVALID_ARG;
	inst.lock.lock();
	defer inst.lock.unlock();
	Slot* dev;
	int status = inst.device_slot(device, &dev);
	if (status) return status;
	// Children go with their device (close-after-lost must be safe + leak-free, RQ-11); queue.c3.
	uint index = handle::index_of(device.v);
	device_teardown(inst, index);
	inst.table.release(index);
	return STATUS_OK;
}

fn int device_caps(Instance* inst, Device device, DeviceCaps* out)
{
	uint host_size;
	int status = out_begin(out, &host_size);
	if (status) return status;
	if (!instance_ok(inst)) return STATUS_INVALID_ARG;
	Slot* dev;
	status = inst.device_slot(device, &dev);
	if (status) return status;
	DeviceCaps caps;  // zeroed
	backend_device_caps(inst, dev, &caps);
	out_finish(out, host_size, &caps, DeviceCaps::size);
	return STATUS_OK;
}
