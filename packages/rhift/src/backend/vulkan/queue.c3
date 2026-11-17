// Vulkan queue (VK-1.2, mirror of D3D12 1.2): the device's graphics VkQueue + one timeline VkSemaphore per queue; the
// semaphore IS the serial timeline. Submit = vkQueueSubmit2 (the lists' command buffers, VK-1.8) signaling (sem, ++submitted)
// under the queue lock (VkQueue is externally synchronized; values and submission order agree). Wait = fast path on
// vkGetSemaphoreCounterValue, else vkWaitSemaphores with the deadline (thread-safe: no event pool, no waiter cap).
// VK_ERROR_DEVICE_LOST → LOST (1.12 builds on it).
// TEST_HOLD (instance TEST_HOOKS): the submit also waits on a second timeline semaphore the host signals
// (vkSignalSemaphore) at the next plain submit / flush / close, so a serial stays deterministically pending
// (timeline semaphores allow wait-before-signal). The hold semaphore is made at queue_open (instance TEST_HOOKS), so
// live_children only moves under the instance mutex (H.1 C13).
// Close / swapchain idle (H.1 C16): vkQueueWaitIdle only after a bounded timeline wait (re-tried on every call). A
// stall at a destroy marks the device wedged: ERROR, no wait-idle, the objects still in use leaked (semaphores,
// swapchain, VkDevice, then the VkInstance + loader) rather than destroyed; a stall at resize is a TIMEOUT.
module rhift::backend::vulkan;
import rhift, rhift::pal, rhift::backend::vulkan::gen;

struct NativeQueue
{
	NativeDevice* dev;
	gen::VkQueue queue;          // the device's graphics queue (one per VkDevice at T0)
	gen::VkSemaphore timeline;   // serial timeline
	gen::VkSemaphore hold;       // TEST_HOLD timeline (instance TEST_HOOKS), made at queue_open
	pal::Mutex lock;             // VkQueue access, submit order, hold state
	bool lock_ok;
	ulong submitted;             // last serial handed out (written under the lock, read atomically)
	ulong hold_value;            // last value the queue waits for on `hold`
	bool hold_pending;           // `hold` not yet signaled up to hold_value
}

fn int queue_open(void* native_device, uint type, uint index, void** out)
{
	*out = null;
	if (type != rhift::QUEUE_GRAPHICS || index != 0) return rhift::STATUS_UNSUPPORTED;  // T0: GRAPHICS 0 only
	NativeDevice* d = native_device;
	NativeQueue* q = pal::mem_alloc(d.inst.alloc, NativeQueue::size, NativeQueue::alignment) ?? null;
	if (!q) return rhift::STATUS_OUT_OF_MEMORY;
	pal::mem_set(q, 0, NativeQueue::size);
	q.dev = d;
	q.queue = d.graphics_queue;
	q.lock.init();
	q.lock_ok = true;
	int status = make_timeline(d, &q.timeline);
	if (!status && d.inst.test_hooks) status = make_timeline(d, &q.hold);
	if (status)
	{
		queue_close(q);
		return status;
	}
	*out = q;
	return rhift::STATUS_OK;
}

fn int make_timeline(NativeDevice* d, gen::VkSemaphore* out) @private
{
	gen::VkSemaphoreTypeCreateInfo type_info = {
		.sType = gen::VK_STRUCTURE_TYPE_SEMAPHORE_TYPE_CREATE_INFO,
		.semaphoreType = gen::VK_SEMAPHORE_TYPE_TIMELINE,
		.initialValue = 0,
	};
	gen::VkSemaphoreCreateInfo info = { .sType = gen::VK_STRUCTURE_TYPE_SEMAPHORE_CREATE_INFO, .pNext = &type_info };
	gen::VkResult r = d.vkd.createSemaphore(d.device, &info, null, out);
	r = made(r, (ulong)*out != 0);  // H.3j G20
	if (r != gen::VK_SUCCESS)
	{
		*out = (gen::VkSemaphore)0;
		return fail(d.log, "vkCreateSemaphore(timeline)", r);
	}
	d.live_children++;
	return rhift::STATUS_OK;
}

fn void destroy_semaphore(NativeDevice* d, gen::VkSemaphore* s) @private
{
	if (!*s) return;
	d.vkd.destroySemaphore(d.device, *s, null);
	*s = (gen::VkSemaphore)0;
	d.live_children--;
}

<*
 The device drained this queue first (device_teardown); close = release a hold, idle the queue (a semaphore must not
 be destroyed while a submission still uses it, even after a timed-out drain), then destroy the semaphores.
*>
fn void queue_close(void* native)
{
	NativeQueue* q = native;
	if (!q) return;
	NativeDevice* d = q.dev;
	if (q.lock_ok) q.lock.lock();
	release_hold(q);
	bool idle = queue_idle(q, CLOSE_WAIT_NS);
	if (q.lock_ok) q.lock.unlock();
	if (!idle)
	{
		// H.1 C16: core's drain already gave up; the semaphores may still be in use: leak them (the device too).
		d.wedged = true;
		if (q.lock_ok) q.lock.destroy();
		pal::mem_free(d.inst.alloc, q);
		return;
	}
	destroy_semaphore(d, &q.hold);
	destroy_semaphore(d, &q.timeline);
	if (q.lock_ok) q.lock.destroy();
	pal::mem_free(d.inst.alloc, q);
}

const ulong CLOSE_WAIT_NS = 1_000_000_000;  // after core's 10 s drain: one more second, then wedged

<*
 H.1 C16: idle the queue only once its timeline reached the last submitted serial within `timeout_ns` (vkQueueWaitIdle
 is unbounded). A stalled timeline logs an ERROR and skips the wait-idle. Caller holds the
 lock (or the queue is not shared yet). True = the queue is idle. The caller decides what a stall means.
*>
fn bool queue_idle(NativeQueue* q, ulong timeout_ns) @private
{
	NativeDevice* d = q.dev;
	if (!q.queue) return true;
	if (q.timeline && q.submitted)
	{
		gen::VkSemaphoreWaitInfo info = {
			.sType = gen::VK_STRUCTURE_TYPE_SEMAPHORE_WAIT_INFO,
			.semaphoreCount = 1,
			.pSemaphores = &q.timeline,
			.pValues = &q.submitted,
		};
		gen::VkResult r = d.vkd.waitSemaphores(d.device, &info, timeout_ns);
		if (r == gen::VK_TIMEOUT)
		{
			say(d.log, rhift::LOG_ERROR, "queue timeline stalled past the idle bound: skipping vkQueueWaitIdle");
			return false;
		}
		// DEVICE_LOST etc.: the wait-idle below returns at once too.
	}
	d.vkd.queueWaitIdle(q.queue);
	return true;
}

<*
 Host-signal the hold semaphore up to the last held value so the queue goes on. Caller holds the lock.
*>
fn void release_hold(NativeQueue* q) @private
{
	if (!q.hold_pending) return;
	gen::VkSemaphoreSignalInfo info = {
		.sType = gen::VK_STRUCTURE_TYPE_SEMAPHORE_SIGNAL_INFO,
		.semaphore = q.hold,
		.value = q.hold_value,
	};
	gen::VkResult r = q.dev.vkd.signalSemaphore(q.dev.device, &info);
	if (r != gen::VK_SUCCESS) fail(q.dev.log, "vkSignalSemaphore (hold)", r);
	q.hold_pending = false;
}

fn int queue_submit(void* native, uint flags, ulong* serial) => queue_submit_lists(native, flags, null, 0, null, 0, serial);

<*
 Run `count` closed lists (NativeList, command.c3) in order, then signal the next serial: one VkSubmitInfo2. The
 command-buffer array is built before the lock (OOM leaves queue + hold state untouched). `swapchains` (NativeSwapchain,
 swapchain.c3): each one's acquired image is waited for (acquire semaphore) and its present semaphore signaled.
*>
fn int queue_submit_lists(void* native, uint flags, void** lists, uint count, void** swapchains, uint swapchain_count,
	ulong* serial)
{
	NativeQueue* q = native;
	NativeDevice* d = q.dev;
	gen::VkCommandBufferSubmitInfo* cbs = null;
	if (count)
	{
		cbs = pal::mem_alloc(d.inst.alloc, (usz)count * gen::VkCommandBufferSubmitInfo::size,
			gen::VkCommandBufferSubmitInfo::alignment) ?? null;
		if (!cbs) return rhift::STATUS_OUT_OF_MEMORY;
		for (uint i = 0; i < count; i++)
		{
			cbs[i] = { .sType = gen::VK_STRUCTURE_TYPE_COMMAND_BUFFER_SUBMIT_INFO,
				.commandBuffer = ((NativeList*)lists[i]).cb };
		}
	}
	defer if (cbs) pal::mem_free(d.inst.alloc, cbs);
	q.lock.lock();
	defer q.lock.unlock();
	if (swapchain_count > rhift::MAX_SUBMIT_SWAPCHAINS) return rhift::STATUS_INTERNAL;  // core bounds it
	gen::VkSemaphoreSubmitInfo[rhift::MAX_SUBMIT_SWAPCHAINS + 1] waits;
	gen::VkSemaphoreSubmitInfo[rhift::MAX_SUBMIT_SWAPCHAINS + 1] signals;
	gen::VkSemaphoreSubmitInfo* wait = &waits[0];
	*wait = { .sType = gen::VK_STRUCTURE_TYPE_SEMAPHORE_SUBMIT_INFO };
	uint wait_count = 0;
	bool held;
	if (flags & rhift::SUBMIT_FLAG_TEST_HOLD)
	{
		if (!q.hold) return rhift::STATUS_INTERNAL;  // core admits TEST_HOLD only with TEST_HOOKS (hold made at open)
		wait.semaphore = q.hold;
		wait.value = q.hold_value + 1;
		wait.stageMask = gen::VK_PIPELINE_STAGE_2_ALL_COMMANDS_BIT;
		wait_count = 1;
		held = true;
	}
	else
	{
		release_hold(q);
	}
	ulong next = q.submitted + 1;
	signals[0] = {
		.sType = gen::VK_STRUCTURE_TYPE_SEMAPHORE_SUBMIT_INFO,
		.semaphore = q.timeline,
		.value = next,
		.stageMask = gen::VK_PIPELINE_STAGE_2_ALL_COMMANDS_BIT,
	};
	for (uint i = 0; i < swapchain_count; i++)
	{
		submit_ops(swapchains[i], &waits[wait_count++], &signals[1 + i]);
	}
	gen::VkSubmitInfo2 info = {
		.sType = gen::VK_STRUCTURE_TYPE_SUBMIT_INFO_2,
		.waitSemaphoreInfoCount = wait_count,
		.pWaitSemaphoreInfos = wait_count ? &waits[0] : null,
		.commandBufferInfoCount = count,
		.pCommandBufferInfos = cbs,
		.signalSemaphoreInfoCount = 1 + swapchain_count,
		.pSignalSemaphoreInfos = &signals[0],
	};
	gen::VkResult r = d.vkd.queueSubmit2(q.queue, 1, &info, (gen::VkFence)0);
	if (r != gen::VK_SUCCESS) return fail(d.log, "vkQueueSubmit2", r);
	for (uint i = 0; i < swapchain_count; i++) submitted(swapchains[i], next);
	if (held)
	{
		q.hold_value++;
		q.hold_pending = true;
	}
	pal::atomic_store(&q.submitted, next, pal::Ordering.RELEASE);
	*serial = next;
	return rhift::STATUS_OK;
}

<*
 Submit a batch that only waits on binary semaphore `sem` (+ signals the next serial): consumes a signal no submit
 will wait on (a dropped swapchain acquire, H.1 A3). Held (TEST_HOLD) work is released first, as by any plain submit.
*>
fn int queue_consume(NativeQueue* q, gen::VkSemaphore sem, ulong* serial)
{
	NativeDevice* d = q.dev;
	*serial = 0;
	q.lock.lock();
	defer q.lock.unlock();
	release_hold(q);
	ulong next = q.submitted + 1;
	gen::VkSemaphoreSubmitInfo wait = { .sType = gen::VK_STRUCTURE_TYPE_SEMAPHORE_SUBMIT_INFO, .semaphore = sem,
		.stageMask = gen::VK_PIPELINE_STAGE_2_ALL_COMMANDS_BIT };
	gen::VkSemaphoreSubmitInfo signal = { .sType = gen::VK_STRUCTURE_TYPE_SEMAPHORE_SUBMIT_INFO,
		.semaphore = q.timeline, .value = next, .stageMask = gen::VK_PIPELINE_STAGE_2_ALL_COMMANDS_BIT };
	gen::VkSubmitInfo2 info = {
		.sType = gen::VK_STRUCTURE_TYPE_SUBMIT_INFO_2,
		.waitSemaphoreInfoCount = 1,
		.pWaitSemaphoreInfos = &wait,
		.signalSemaphoreInfoCount = 1,
		.pSignalSemaphoreInfos = &signal,
	};
	gen::VkResult r = d.vkd.queueSubmit2(q.queue, 1, &info, (gen::VkFence)0);
	if (r != gen::VK_SUCCESS) return fail(d.log, "vkQueueSubmit2 (dropped acquire)", r);
	pal::atomic_store(&q.submitted, next, pal::Ordering.RELEASE);
	*serial = next;
	return rhift::STATUS_OK;
}

fn ulong queue_submitted(void* native) => pal::atomic_load(&((NativeQueue*)native).submitted, pal::Ordering.ACQUIRE);

fn int queue_completed(void* native, ulong* out, bool quiet)
{
	*out = 0;
	NativeQueue* q = native;
	ulong done;
	gen::VkResult r = q.dev.vkd.getSemaphoreCounterValue(q.dev.device, q.timeline, &done);
	if (r != gen::VK_SUCCESS) return quiet ? status_of(r) : fail(q.dev.log, "vkGetSemaphoreCounterValue", r);
	*out = clamp_completed(done, queue_submitted(q));  // H.3j G25
	return rhift::STATUS_OK;
}

<*
 H.3j G25: a timeline value past the last serial handed out is never reported (a driver lie, or the submit racing
 the `submitted` store): completed <= submitted, so nothing is read as done before its submit returned. Pure.
*>
fn ulong clamp_completed(ulong done, ulong submitted) @inline => done < submitted ? done : submitted;

fn int queue_wait(void* native, ulong serial, ulong timeout_ns)
{
	NativeQueue* q = native;
	NativeDevice* d = q.dev;
	ulong done;
	gen::VkResult r = d.vkd.getSemaphoreCounterValue(d.device, q.timeline, &done);
	if (r != gen::VK_SUCCESS) return fail(d.log, "vkGetSemaphoreCounterValue", r);
	if (clamp_completed(done, queue_submitted(q)) >= serial) return rhift::STATUS_OK;  // H.3j G28: as G25
	if (!timeout_ns) return rhift::STATUS_TIMEOUT;
	gen::VkSemaphoreWaitInfo info = {
		.sType = gen::VK_STRUCTURE_TYPE_SEMAPHORE_WAIT_INFO,
		.semaphoreCount = 1,
		.pSemaphores = &q.timeline,
		.pValues = &serial,
	};
	// UINT64_MAX = no deadline (Vulkan's own "infinite"); a driver may still return VK_TIMEOUT for it: retried.
	for (;;)
	{
		r = d.vkd.waitSemaphores(d.device, &info, timeout_ns);
		if (r == gen::VK_SUCCESS) return rhift::STATUS_OK;
		if (r == gen::VK_TIMEOUT)
		{
			if (timeout_ns == rhift::TIMEOUT_INFINITE) continue;
			return rhift::STATUS_TIMEOUT;
		}
		return fail(d.log, "vkWaitSemaphores", r);
	}
}

fn void queue_flush(void* native)
{
	NativeQueue* q = native;
	q.lock.lock();
	release_hold(q);
	q.lock.unlock();
}
