// Queue entries (M1 1.2): device_queue, queue_submit (with lists: command.c3 submit_lists), queue_serial_completed,
// queue_wait, device_wait_idle, and the device teardown shared by device_destroy / instance_destroy. A queue is a
// device-owned singleton per (type, index): the slot (type TYPE_QUEUE, owner = device, state = type << 8 | index,
// data = backend object) is made on the first device_queue call and reused after. Serial timeline = per queue
// (backend.c3 hooks): submit 1, 2, ...; completes in order. Every entry looks its slot up under the instance mutex
// (queue_serial_completed holds it across the cheap read; a submit with lists holds it while it validates + submits:
// it never blocks on the GPU). queue_wait, device_wait_idle and an empty submit drop it for the backend call inside
// the device's in-call count, which device_destroy / instance_destroy wait for (H.1 A2, H.2a).
module rhift;
import rhift::pal, rhift::core::handle, rhift::core::text;

// Blocking-destroy stand-in bound: 10 s per queue, then log + go on; also device_destroy / instance_destroy's wait
// for unlocked calls (Instance.destroy_wait_ns).
const ulong DESTROY_WAIT_NS = 10_000_000_000;
const uint MAX_IDLE_QUEUES = 12;               // device_wait_idle snapshot: 3 types x RHIFT_MAX_QUEUES_PER_TYPE 4 (F1)

fn int device_queue(Instance* inst, Device device, uint type, uint index, Queue* out)
{
	if (!out) return STATUS_INVALID_ARG;
	*out = {};
	if (!instance_ok(inst)) return STATUS_INVALID_ARG;
	if (type > QUEUE_COPY) return STATUS_INVALID_ARG;
	if (index > 0xFF) return STATUS_UNSUPPORTED;
	inst.lock.lock();
	defer inst.lock.unlock();
	Slot* dev;
	int status = inst.device_slot(device, &dev);
	if (status) return status;
	uint owner = handle::index_of(device.v);
	ushort key = (ushort)(type << 8 | index);
	for (uint i = 0; i < inst.table.high_water; i++)
	{
		Slot* q = &inst.table.slots[i];
		if (q.type == TYPE_QUEUE && q.owner == owner && q.state == key)
		{
			out.v = handle::make(TYPE_QUEUE, q.generation, i);
			return STATUS_OK;
		}
	}
	void* native;
	status = backend_queue_open(inst, dev, type, index, &native);
	if (status) return status;
	ulong h = inst.table.alloc(TYPE_QUEUE, owner);
	if (!h)
	{
		backend_queue_close(inst, native);
		return STATUS_OUT_OF_MEMORY;
	}
	Slot* s = &inst.table.slots[handle::index_of(h)];
	s.state = key;
	s.data = (ulong)(uptr)native;
	out.v = h;
	return STATUS_OK;
}

<*
 Queue handle -> its slot; no device given (the submit entry has none).
*>
fn int Instance.queue_slot(&self, Queue queue, Slot** out)
{
	int status = check_status(self.table.lookup(queue.v, TYPE_QUEUE, out));
	if (status) return status;
	if (self.table.slots[(*out).owner].thread & DEVICE_DYING || self.dying)  // device / instance being destroyed (H.1 A2, H.2a)
	{
		*out = null;
		return STATUS_STALE_HANDLE;
	}
	return STATUS_OK;
}

fn int queue_submit(Instance* inst, Queue queue, SubmitDesc* desc, ulong* out_serial)
{
	if (!out_serial) return STATUS_INVALID_ARG;
	*out_serial = 0;
	if (!instance_ok(inst)) return STATUS_INVALID_ARG;
	SubmitDesc d;
	int status = read_desc(desc, SubmitDesc::size, SubmitDesc::size, &d);
	if (status) return status;
	if (d.flags & ~SUBMIT_FLAGS_ALL) return STATUS_UNSUPPORTED;
	// Counts bound what the host can make us read (trust boundary): checked before any array is touched.
	if (d.list_count > MAX_SUBMIT_LISTS || d.wait_count > MAX_SUBMIT_FENCE_OPS ||
		d.signal_count > MAX_SUBMIT_FENCE_OPS || d.swapchain_count > MAX_SUBMIT_SWAPCHAINS) return STATUS_INVALID_ARG;
	if ((d.list_count && !d.lists) || (d.wait_count && !d.waits) || (d.signal_count && !d.signals) ||
		(d.swapchain_count && !d.swapchains)) return STATUS_INVALID_ARG;
	// Fences are F: refused, never ignored.
	if (d.wait_count || d.signal_count) return STATUS_UNSUPPORTED;
	if ((d.flags & SUBMIT_FLAG_TEST_HOLD) && !(inst.flags & INSTANCE_FLAG_TEST_HOOKS)) return STATUS_UNSUPPORTED;
	if (!d.list_count && !d.swapchain_count)
	{
		// Empty submit: looked up under the mutex, run without it; the device's in-call count keeps the queue alive.
		Slot* q;
		inst.lock.lock();
		status = inst.queue_slot(queue, &q);
		Slot* dev = status ? null : &inst.table.slots[q.owner];
		if (dev) inst.device_enter(dev);
		inst.lock.unlock();
		if (status) return status;
		status = backend_queue_submit(inst, q, d.flags, out_serial);
		inst.device_leave(dev);
		return status;
	}
	// Lists (1.8) + swapchains (1.10): their core objects are freed only under the instance mutex, so validation +
	// submit hold it (lock order: instance, then the backend queue lock). Swapchains are checked first: a refused
	// swapchain leaves the lists unsubmitted.
	inst.lock.lock();
	defer inst.lock.unlock();
	Slot* q;
	status = inst.queue_slot(queue, &q);
	if (status) return status;
	SwapchainObj*[MAX_SUBMIT_SWAPCHAINS] scs;
	status = submit_swapchains_check(inst, q, handle::index_of(queue.v), d.swapchains, d.swapchain_count, &scs[0]);
	if (status) return status;
	void*[MAX_SUBMIT_SWAPCHAINS] sc_natives;
	for (uint i = 0; i < d.swapchain_count; i++) sc_natives[i] = scs[i].native;
	status = d.list_count ? submit_lists(inst, q, d.lists, d.list_count, d.flags, &sc_natives[0], d.swapchain_count, out_serial)
		: backend_queue_submit_lists(inst, q, d.flags, null, 0, &sc_natives[0], d.swapchain_count, out_serial);
	if (status) return status;
	for (uint i = 0; i < d.swapchain_count; i++) scs[i].state = SC_SUBMITTED;
	return STATUS_OK;
}

fn int queue_serial_completed(Instance* inst, Device device, Queue queue, ulong* out)
{
	if (!out) return STATUS_INVALID_ARG;
	*out = 0;
	if (!instance_ok(inst)) return STATUS_INVALID_ARG;
	inst.lock.lock();  // a cheap read: held across it (H.1 A2: device_destroy frees the queue under the mutex)
	defer inst.lock.unlock();
	Slot* q;
	int status = inst.owned_slot(device, queue.v, TYPE_QUEUE, &q);
	if (status) return status;
	return backend_queue_completed(inst, q, out);
}

fn int queue_wait(Instance* inst, Device device, Queue queue, ulong serial, ulong timeout_ns)
{
	if (!instance_ok(inst)) return STATUS_INVALID_ARG;
	Slot* q;
	Slot* dev;
	int status = inst.enter_owned(device, queue.v, TYPE_QUEUE, &q, &dev);
	if (status) return status;
	defer inst.device_leave(dev);
	// Serial 0 and anything past the last submitted one was never issued by this queue.
	if (!serial || serial > backend_queue_submitted(inst, q)) return STATUS_INVALID_ARG;
	return backend_queue_wait(inst, q, serial, timeout_ns);
}

<*
 Wait until every queue of the device has completed all it submitted. The queue list is snapshotted under the mutex;
 the (possibly long) waits run without it, inside the device's in-call count (device_destroy waits for it, so the
 snapshot stays the device's live queues: no generation recheck needed after the unlock).
*>
fn int device_wait_idle(Instance* inst, Device device)
{
	if (!instance_ok(inst)) return STATUS_INVALID_ARG;
	Slot*[MAX_IDLE_QUEUES] queues;
	uint n = 0;
	inst.lock.lock();
	Slot* dev;
	int status = inst.device_slot(device, &dev);
	if (!status)
	{
		uint owner = handle::index_of(device.v);
		for (uint i = 0; i < inst.table.high_water && n < MAX_IDLE_QUEUES; i++)
		{
			Slot* q = &inst.table.slots[i];
			if (q.type == TYPE_QUEUE && q.owner == owner) queues[n++] = q;
		}
		inst.device_enter(dev);
	}
	inst.lock.unlock();
	if (status) return status;
	defer inst.device_leave(dev);
	int result = STATUS_OK;
	for (uint i = 0; i < n; i++)
	{
		backend_queue_flush(inst, queues[i]);
		ulong last = backend_queue_submitted(inst, queues[i]);
		if (!last) continue;
		int s = backend_queue_wait(inst, queues[i], last, TIMEOUT_INFINITE);
		if (s && !result) result = s;
	}
	return result;
}

<*
 Close the device at `index` (caller holds the instance mutex, or is instance_destroy): the blocking-destroy stand-in
 (M1-OC7: until deferred retire lands, destroying GPU objects waits for the device's last submitted serial; bounded
 so a hung GPU cannot hang the host), then every child (queues release their native object), then the native device.
*>
fn void device_teardown(Instance* inst, uint index)
{
	Slot* dev = &inst.table.slots[index];
	device_drain(inst, index);
	// Views before textures (a view's backend object may reference its texture / the device's descriptor heaps).
	for (uint i = 0; i < inst.table.high_water; i++)
	{
		Slot* s = &inst.table.slots[i];
		if (s.type != TYPE_TEXTURE_VIEW || s.owner != index) continue;
		resource_free(inst, s);
		inst.table.release(i);
	}
	// Swapchains next: each releases its image texture slots (which the sweep below must not reach first), then the
	// native swapchain (before its queue + the device close).
	for (uint i = 0; i < inst.table.high_water; i++)
	{
		Slot* s = &inst.table.slots[i];
		if (s.type != TYPE_SWAPCHAIN || s.owner != index) continue;
		resource_free(inst, s);
		inst.table.release(i);
	}
	for (uint i = 0; i < inst.table.high_water; i++)
	{
		Slot* s = &inst.table.slots[i];
		if (!s.type || s.type == TYPE_DEVICE || s.owner != index) continue;
		if (s.type == TYPE_QUEUE)
		{
			backend_queue_close(inst, (void*)(uptr)s.data);
			s.data = 0;
		}
		resource_free(inst, s);
		inst.table.release(i);
	}
	backend_device_close(inst, dev);
}

<*
 Wait for `last` on `q` without allocating: poll the completed serial with 1 ms naps (an OS event that is never
 signaled; pal::sleep_ms when the OS refuses one: never a tight spin), bounded at Instance.destroy_wait_ns
 (DESTROY_WAIT_NS). OK, TIMEOUT, or LOST. A query that fails otherwise (Vulkan vkGetSemaphoreCounterValue OOM ->
 INTERNAL) is retried until the deadline: an early return would let device_drain free objects the GPU may still use
 with no ERROR line (H.2 close). Failures back off (1 ms doubling to DRAIN_BACKOFF_MS) and log one ERROR line per
 drain (the first; later queries are quiet): no log flood under the instance mutex.
*>
const uint DRAIN_BACKOFF_MS = 100;

fn int drain_poll(Instance* inst, Slot* q, ulong last) @private
{
	pal::Event nap;
	bool napping = true;
	if (catch nap.init(false)) napping = false;
	defer { if (napping) nap.destroy(); }
	ulong start = pal::time_now_ns();
	ulong deadline = inst.destroy_wait_ns > ulong::max - start ? ulong::max : start + inst.destroy_wait_ns;
	uint nap_ms = 1;
	bool logged = false;
	for (;;)
	{
		ulong done;
		int status = backend_queue_completed(inst, q, &done, logged);
		if (status == STATUS_LOST)
		{
			// A quiet query does not log its own LOST: say it once (Vulkan OOM then device loss).
			if (logged) inst.log.line(LOG_ERROR, "rhift: device lost while a destroy drained its queue");
			return status;
		}
		if (status == STATUS_OK && done >= last) return STATUS_OK;
		ulong now = pal::time_now_ns();
		if (now >= deadline) return STATUS_TIMEOUT;
		uint ms = 1;
		if (status != STATUS_OK)
		{
			logged = true;
			ms = nap_ms;
			nap_ms = nap_ms >= DRAIN_BACKOFF_MS / 2 ? DRAIN_BACKOFF_MS : nap_ms * 2;
		}
		else
		{
			nap_ms = 1;
		}
		ulong left_ms = (deadline - now) / 1_000_000 + 1;
		if (ms > left_ms) ms = (uint)left_ms;
		if (napping)
		{
			(void)nap.wait((ulong)ms * 1_000_000);
		}
		else
		{
			pal::sleep_ms(ms);
		}
	}
}

<*
 Blocking-destroy stand-in (M1-OC7): wait for the last submitted serial of every queue of the device at `index`
 (caller holds the instance mutex), held (TEST_HOLD) work released first, bounded at destroy_wait_ns per queue (then
 an ERROR line and the caller releases anyway). A wait the backend cannot run (OUT_OF_MEMORY: no wait event) falls
 back to drain_poll: a destroy never frees objects the GPU may still use (H.2e alloc sweep: use-after-free crash).
 Only OK / LOST end it early; anything else ends in the TIMEOUT ERROR line.
*>
fn void device_drain(Instance* inst, uint index)
{
	for (uint i = 0; i < inst.table.high_water; i++)
	{
		Slot* q = &inst.table.slots[i];
		if (q.type != TYPE_QUEUE || q.owner != index) continue;
		backend_queue_flush(inst, q);
		ulong last = backend_queue_submitted(inst, q);
		if (!last) continue;
		int waited = backend_queue_wait(inst, q, last, inst.destroy_wait_ns);
		if (waited != STATUS_OK && waited != STATUS_TIMEOUT && waited != STATUS_LOST) waited = drain_poll(inst, q, last);
		if (waited == STATUS_TIMEOUT)
		{
			TextBuf t;
			t.put("rhift: queue still busy after ");
			t.put_uint(inst.destroy_wait_ns / 1_000_000);
			t.put(" ms while destroying its objects: releasing anyway");
			inst.log.line(LOG_ERROR, t.view());
		}
	}
}
