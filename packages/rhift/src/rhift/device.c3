// Device-scoped entries: device, buffer, command list. Creation / destruction under the instance mutex (thread-safe);
// queries + recording calls read their slot unlocked (the table never moves). Command list recording = the thread
// that began it (pal::thread_id), else WRONG_THREAD, checked in every build mode.
module rhift;
import rhift::pal, rhift::core::handle;

const ushort LIST_RECORDING = 1;
const ushort LIST_ENDED = 2;

fn int device_create(Instance* inst, DeviceDesc* desc, Device* out)
{
	if (!out) return STATUS_INVALID_ARG;
	*out = {};
	if (!instance_ok(inst)) return STATUS_INVALID_ARG;
	DeviceDesc d;
	int status = read_desc(desc, DEVICE_DESC_MIN_SIZE, DeviceDesc::size, &d);
	if (status) return status;
	if (d.flags || d.features || d.reserved0) return STATUS_UNSUPPORTED;
	uint frames = d.frames_in_flight ? d.frames_in_flight : 2;
	if (frames > 8) return STATUS_INVALID_ARG;
	if (d.mode != DEVICE_MODE_OWN) return d.mode == DEVICE_MODE_ADOPT ? STATUS_UNSUPPORTED : STATUS_INVALID_ARG;
	if (d.adapter_index >= backend_adapter_count(inst)) return STATUS_INVALID_ARG;
	inst.lock.lock();
	defer inst.lock.unlock();
	ulong h = inst.table.alloc(TYPE_DEVICE, handle::NO_SLOT);
	if (!h) return STATUS_OUT_OF_MEMORY;
	Slot* s = &inst.table.slots[handle::index_of(h)];
	s.state = (ushort)frames;
	void* native;
	status = backend_device_open(inst, d.adapter_index, &native);
	if (status)
	{
		inst.table.release(handle::index_of(h));
		return status;
	}
	s.data = (ulong)(uptr)native;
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
	// Children go with their device (close-after-lost must be safe + leak-free, RQ-11).
	uint index = handle::index_of(device.v);
	for (uint i = 0; i < inst.table.high_water; i++)
	{
		Slot* s = &inst.table.slots[i];
		if (s.type && s.type != TYPE_DEVICE && s.owner == index) inst.table.release(i);
	}
	backend_device_close(inst, dev);
	inst.table.release(index);
	return STATUS_OK;
}

fn int buffer_create(Instance* inst, Device device, BufferDesc* desc, Buffer* out)
{
	if (!out) return STATUS_INVALID_ARG;
	*out = {};
	if (!instance_ok(inst)) return STATUS_INVALID_ARG;
	BufferDesc d;
	int status = read_desc(desc, BufferDesc::size, BufferDesc::size, &d);
	if (status) return status;
	if (!d.usage || !d.byte_size || d.byte_size > MAX_BUFFER_SIZE) return STATUS_INVALID_ARG;
	if (d.usage & ~BUFFER_USAGE_ALL) return STATUS_UNSUPPORTED;
	inst.lock.lock();
	defer inst.lock.unlock();
	Slot* dev;
	status = inst.device_slot(device, &dev);
	if (status) return status;
	ulong h = inst.table.alloc(TYPE_BUFFER, handle::index_of(device.v));
	if (!h) return STATUS_OUT_OF_MEMORY;
	inst.table.slots[handle::index_of(h)].data = d.byte_size;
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
	inst.table.release(handle::index_of(buffer.v));
	return STATUS_OK;
}

fn int buffer_byte_size(Instance* inst, Device device, Buffer buffer, ulong* out)
{
	if (!out) return STATUS_INVALID_ARG;
	*out = 0;
	if (!instance_ok(inst)) return STATUS_INVALID_ARG;
	Slot* s;
	int status = inst.owned_slot(device, buffer.v, TYPE_BUFFER, &s);
	if (status) return status;
	*out = s.data;
	return STATUS_OK;
}

fn int command_list_begin(Instance* inst, Device device, CommandListDesc* desc, CommandList* out)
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
	Slot* dev;
	status = inst.device_slot(device, &dev);
	if (status) return status;
	ulong h = inst.table.alloc(TYPE_COMMAND_LIST, handle::index_of(device.v));
	if (!h) return STATUS_OUT_OF_MEMORY;
	Slot* s = &inst.table.slots[handle::index_of(h)];
	s.thread = pal::thread_id();
	s.state = LIST_RECORDING;
	out.v = h;
	return STATUS_OK;
}

fn int command_list_end(Instance* inst, CommandList list)
{
	if (!instance_ok(inst)) return STATUS_INVALID_ARG;
	Slot* s;
	int status = check_status(inst.table.lookup(list.v, TYPE_COMMAND_LIST, &s));
	if (status) return status;
	if (s.thread != pal::thread_id()) return STATUS_WRONG_THREAD;
	if (s.state != LIST_RECORDING) return STATUS_INVALID_ARG;
	s.state = LIST_ENDED;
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
	inst.table.release(handle::index_of(list.v));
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
