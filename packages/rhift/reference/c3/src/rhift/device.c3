// Device-scoped entries: device + caps (buffers / textures / views: resource.c3; pools + lists: command.c3).
// Every entry looks its slot up under the instance mutex (creation / destruction / device_caps hold it throughout).
// The calls that block (queue_wait, device_wait_idle, empty queue_submit, swapchain acquire / present) run the backend
// with the mutex dropped inside the device's in-call count; device_destroy and instance_destroy wait for that count
// (H.1 A2, H.2a).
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
	if (inst.dying) return STATUS_INVALID_ARG;  // H.2a: instance_destroy is waiting for this instance's calls
	ulong h = inst.table.alloc(TYPE_DEVICE, handle::NO_SLOT);
	if (!h) return STATUS_OUT_OF_MEMORY;
	Slot* s = &inst.table.slots[handle::index_of(h)];
	s.state = (ushort)frames;
	void* native;
	status = backend_device_open(inst, d.adapter_index, &d, &native);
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

<*
 H.1 A2: calls on device `index` run the backend outside the instance mutex (queue_wait, device_wait_idle, empty
 queue_submit). Caller holds the mutex. Mark the device dying (every new lookup of it or its children: STALE_HANDLE),
 release held (TEST_HOLD) work so waiters finish, then wait for the in-call count to reach 0 with the mutex dropped,
 bounded at DESTROY_WAIT_NS. On timeout the device stays alive (dying cleared) and destroy returns TIMEOUT.
*>
fn int device_quiesce(Instance* inst, uint index) @private
{
	Slot* dev = &inst.table.slots[index];
	dev.thread |= DEVICE_DYING;
	for (uint i = 0; i < inst.table.high_water; i++)
	{
		Slot* q = &inst.table.slots[i];
		if (q.type == TYPE_QUEUE && q.owner == index) backend_queue_flush(inst, q);
	}
	pal::Event nap;  // only a bounded sleep: never signaled
	bool napping = true;
	if (catch nap.init(false)) napping = false;
	ulong start = pal::time_now_ns();
	ulong deadline = inst.destroy_wait_ns > ulong::max - start ? ulong::max : start + inst.destroy_wait_ns;
	inst.quiescing++;  // H.2a: instance_destroy waits for this nap too (it must not free the instance under it)
	while (dev.thread & ~DEVICE_DYING && pal::time_now_ns() < deadline)
	{
		inst.lock.unlock();
		if (napping)
		{
			(void)nap.wait(1_000_000);
		}
		else
		{
			pal::sleep_ms(1);  // no OS event: still never a tight spin
		}
		inst.lock.lock();
	}
	inst.quiescing--;
	if (napping) nap.destroy();
	if (!(dev.thread & ~DEVICE_DYING)) return STATUS_OK;
	dev.thread &= ~DEVICE_DYING;
	inst.log.line(LOG_ERROR, "rhift: device_destroy: calls on the device still running at the destroy deadline: device kept");
	return STATUS_TIMEOUT;
}

fn int device_destroy(Instance* inst, Device device)
{
	if (!instance_ok(inst)) return STATUS_INVALID_ARG;
	inst.lock.lock();
	defer inst.lock.unlock();
	Slot* dev;
	int status = inst.device_slot(device, &dev);
	if (status) return status;
	uint index = handle::index_of(device.v);
	if (dev.thread)
	{
		status = device_quiesce(inst, index);
		if (status) return status;
	}
	// Children go with their device (close-after-lost must be safe + leak-free, RQ-11); queue.c3.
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
	inst.lock.lock();  // H.1 A2: a cheap read, held across it so device_destroy cannot free the device under it
	defer inst.lock.unlock();
	Slot* dev;
	status = inst.device_slot(device, &dev);
	if (status) return status;
	DeviceCaps caps;  // zeroed
	backend_device_caps(inst, dev, &caps);
	out_finish(out, host_size, &caps, DeviceCaps::size);
	return STATUS_OK;
}
