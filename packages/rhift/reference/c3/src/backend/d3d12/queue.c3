// D3D12 queue (M1 1.2): one DIRECT ID3D12CommandQueue + one ID3D12Fence per queue; the fence IS the serial timeline.
// Submit = ExecuteCommandLists (1.8, when lists) then Signal(fence, ++submitted) under the queue lock, so fence values and
// submission order agree. Wait = fast path on GetCompletedValue, else SetEventOnCompletion on a pooled event + a
// deadline loop that re-reads the fence (an event wake alone is never trusted: a stale registration from an earlier
// timed-out wait may fire a reused event). Event pool (H0f): free list that grows on demand, one node per concurrent
// waiter high-water, no cap; only a failed allocation -> OUT_OF_MEMORY. Nodes never move and live as long as the queue
// (never closed while a registration can still fire). Completed == UINT64_MAX = device removed → LOST (1.12 builds on it).
// TEST_HOLD (instance TEST_HOOKS): the queue GPU-waits on a second fence the CPU signals at the next plain submit /
// flush / close, so a serial stays deterministically pending.
module rhift::backend::d3d12 @feat(WIN32);
import rhift, rhift::pal, rhift::backend::d3d12::gen;

struct WaitEvent
{
	pal::Event event;
	WaitEvent* next_free;  // free list link (valid while free)
	WaitEvent* next_all;   // every node of the queue, for queue_close
}

struct NativeQueue
{
	NativeDevice* dev;
	void* queue;        // ID3D12CommandQueue
	void* fence;        // ID3D12Fence: the serial timeline
	void* hold_fence;   // ID3D12Fence, made on the first TEST_HOLD submit
	pal::Mutex lock;    // submit order, hold state (held across a present: swapchain_present)
	bool lock_ok;
	pal::Mutex event_lock;  // the event pool only (H.1 B5): a waiter never queues behind a present / submit
	bool event_lock_ok;
	ulong submitted;    // last serial handed out (written under the lock, read atomically)
	ulong hold_value;   // last value the queue waits for on hold_fence
	bool hold_pending;  // hold_fence not yet signaled up to hold_value
	WaitEvent* events_all;   // every event made (grows on demand, freed at close)
	WaitEvent* events_free;  // idle events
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
	q.lock.init();
	q.lock_ok = true;
	q.event_lock.init();
	q.event_lock_ok = true;
	int status = make_queue(q);
	if (status)
	{
		queue_close(q);
		return status;
	}
	*out = q;
	return rhift::STATUS_OK;
}

fn int make_queue(NativeQueue* q) @private
{
	NativeDevice* d = q.dev;
	gen::D3D12CommandQueueDesc desc = {
		.type = gen::D3D12_COMMAND_LIST_TYPE_DIRECT,
		.priority = gen::D3D12_COMMAND_QUEUE_PRIORITY_NORMAL,
		.flags = gen::D3D12_COMMAND_QUEUE_FLAG_NONE,
	};
	int hr = ((gen::FnID3D12Device_CreateCommandQueue)slot(d.device, gen::ID3D12DEVICE_CREATECOMMANDQUEUE))(
		d.device, &desc, &gen::iid_ID3D12CommandQueue, &q.queue);
	if (hr < 0) return fail(d.log, "ID3D12Device::CreateCommandQueue", hr);
	hr = ((gen::FnID3D12Device_CreateFence)slot(d.device, gen::ID3D12DEVICE_CREATEFENCE))(
		d.device, 0, gen::D3D12_FENCE_FLAG_NONE, &gen::iid_ID3D12Fence, &q.fence);
	if (hr < 0) return fail(d.log, "ID3D12Device::CreateFence", hr);
	return rhift::STATUS_OK;
}

<*
 The device drained this queue first (device_teardown); close = release the natives, then the events (nothing can
 fire them any more).
*>
fn void queue_close(void* native)
{
	NativeQueue* q = native;
	if (!q) return;
	if (q.hold_pending) release_hold(q);
	release(&q.hold_fence);
	release(&q.fence);
	release(&q.queue);
	for (WaitEvent* e = q.events_all; e;)
	{
		WaitEvent* next = e.next_all;
		e.event.destroy();
		pal::mem_free(q.dev.inst.alloc, e);
		e = next;
	}
	if (q.lock_ok) q.lock.destroy();
	if (q.event_lock_ok) q.event_lock.destroy();
	pal::mem_free(q.dev.inst.alloc, q);
}

<*
 CPU-signal the hold fence up to the last held value so the queue goes on. Caller holds the lock (or is closing).
*>
fn void release_hold(NativeQueue* q) @private
{
	if (!q.hold_pending) return;
	((gen::FnID3D12Fence_Signal)slot(q.hold_fence, gen::ID3D12FENCE_SIGNAL))(q.hold_fence, q.hold_value);
	q.hold_pending = false;
}

fn int queue_submit(void* native, uint flags, ulong* serial) => queue_submit_lists(native, flags, null, 0, serial);

<*
 Run `count` closed lists (NativeList, command.c3) in order, then signal the next serial.
*>
fn int queue_submit_lists(void* native, uint flags, void** lists, uint count, ulong* serial)
{
	NativeQueue* q = native;
	Log* log = q.dev.log;
	q.lock.lock();
	defer q.lock.unlock();
	if (flags & rhift::SUBMIT_FLAG_TEST_HOLD)
	{
		if (!q.hold_fence)
		{
			int hr = ((gen::FnID3D12Device_CreateFence)slot(q.dev.device, gen::ID3D12DEVICE_CREATEFENCE))(
				q.dev.device, 0, gen::D3D12_FENCE_FLAG_NONE, &gen::iid_ID3D12Fence, &q.hold_fence);
			if (hr < 0) return fail(log, "ID3D12Device::CreateFence (hold)", hr);
		}
		int hr = ((gen::FnID3D12CommandQueue_Wait)slot(q.queue, gen::ID3D12COMMANDQUEUE_WAIT))(
			q.queue, q.hold_fence, q.hold_value + 1);
		if (hr < 0) return fail(log, "ID3D12CommandQueue::Wait (hold)", hr);
		q.hold_value++;
		q.hold_pending = true;
	}
	else
	{
		release_hold(q);
	}
	if (count)
	{
		// ID3D12CommandList* array, in place over the NativeList* array (same length: one pointer each).
		for (uint i = 0; i < count; i++) lists[i] = ((NativeList*)lists[i]).list;
		((gen::FnID3D12CommandQueue_ExecuteCommandLists)slot(q.queue, gen::ID3D12COMMANDQUEUE_EXECUTECOMMANDLISTS))(
			q.queue, count, lists);
	}
	ulong next = q.submitted + 1;
	int hr = ((gen::FnID3D12CommandQueue_Signal)slot(q.queue, gen::ID3D12COMMANDQUEUE_SIGNAL))(q.queue, q.fence, next);
	if (hr < 0) return fail(log, "ID3D12CommandQueue::Signal", hr);
	pal::atomic_store(&q.submitted, next, pal::Ordering.RELEASE);
	*serial = next;
	return rhift::STATUS_OK;
}

fn ulong queue_submitted(void* native) => pal::atomic_load(&((NativeQueue*)native).submitted, pal::Ordering.ACQUIRE);

fn ulong fence_completed(NativeQueue* q) @private
	=> ((gen::FnID3D12Fence_GetCompletedValue)slot(q.fence, gen::ID3D12FENCE_GETCOMPLETEDVALUE))(q.fence);

fn int queue_completed(void* native, ulong* out, bool quiet)  // never logs: removal is LOST, not an ERROR here
{
	*out = 0;
	ulong done = fence_completed((NativeQueue*)native);
	if (done == ulong::max) return rhift::STATUS_LOST;  // device removed
	*out = done;
	return rhift::STATUS_OK;
}

fn int queue_wait(void* native, ulong serial, ulong timeout_ns)
{
	NativeQueue* q = native;
	ulong done = fence_completed(q);
	if (done == ulong::max) return rhift::STATUS_LOST;
	if (done >= serial) return rhift::STATUS_OK;
	if (!timeout_ns) return rhift::STATUS_TIMEOUT;
	ulong start = pal::time_now_ns();
	bool infinite = timeout_ns == rhift::TIMEOUT_INFINITE || timeout_ns > ulong::max - start;
	ulong deadline = infinite ? 0 : start + timeout_ns;
	WaitEvent* node;
	int status = take_event(q, &node);
	if (status) return status;
	pal::Event* event = &node.event;
	for (;;)
	{
		if (catch event.reset())
		{
			status = rhift::STATUS_INTERNAL;
			break;
		}
		int hr = ((gen::FnID3D12Fence_SetEventOnCompletion)slot(q.fence, gen::ID3D12FENCE_SETEVENTONCOMPLETION))(
			q.fence, serial, event.native());
		if (hr < 0)
		{
			status = fail(q.dev.log, "ID3D12Fence::SetEventOnCompletion", hr);
			break;
		}
		ulong remaining = pal::WAIT_INFINITE;
		if (!infinite)
		{
			ulong now = pal::time_now_ns();
			remaining = now >= deadline ? 0 : deadline - now;
		}
		pal::WaitResult? waited = event.wait(remaining);
		if (catch waited)
		{
			status = rhift::STATUS_INTERNAL;
			break;
		}
		done = fence_completed(q);
		if (done == ulong::max)
		{
			status = rhift::STATUS_LOST;
			break;
		}
		if (done >= serial) break;
		if (!infinite && pal::time_now_ns() >= deadline)
		{
			status = rhift::STATUS_TIMEOUT;
			break;
		}
	}
	give_event(q, node);
	return status;
}

<*
 An idle wait event: reuse a free one, else make one (no cap). Allocation failure -> OUT_OF_MEMORY; an event the OS
 refuses -> INTERNAL.
*>
fn int take_event(NativeQueue* q, WaitEvent** out) @private
{
	q.event_lock.lock();
	defer q.event_lock.unlock();
	WaitEvent* e = q.events_free;
	if (e)
	{
		q.events_free = e.next_free;
		*out = e;
		return rhift::STATUS_OK;
	}
	e = pal::mem_alloc(q.dev.inst.alloc, WaitEvent::size, WaitEvent::alignment) ?? null;
	if (!e)
	{
		say(q.dev.log, rhift::LOG_ERROR, "queue_wait: wait event allocation failed");
		return rhift::STATUS_OUT_OF_MEMORY;
	}
	pal::mem_set(e, 0, WaitEvent::size);
	if (catch e.event.init(false))
	{
		pal::mem_free(q.dev.inst.alloc, e);
		say(q.dev.log, rhift::LOG_ERROR, "queue_wait: wait event not creatable");
		return rhift::STATUS_INTERNAL;
	}
	e.next_all = q.events_all;
	q.events_all = e;
	*out = e;
	return rhift::STATUS_OK;
}

fn void give_event(NativeQueue* q, WaitEvent* e) @private
{
	q.event_lock.lock();
	e.next_free = q.events_free;
	q.events_free = e;
	q.event_lock.unlock();
}

fn void queue_flush(void* native)
{
	NativeQueue* q = native;
	q.lock.lock();
	release_hold(q);
	q.lock.unlock();
}
