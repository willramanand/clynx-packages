// NONE backend: no GPU. Objects exist only as handle-table slots, so every ABI check (descs, handles, threads) runs
// with nothing below it (tests, ABI fuzzing). The core calls these hooks where a real backend creates / frees
// native objects (src/rhift/backend.c3). One virtual adapter; caps = the T0 floor every real backend meets.
module rhift::backend::none;
import rhift, rhift::pal;

fn int instance_open(pal::Allocator* a, Log* log, uint flags, void** out)
{
	*out = null;
	return rhift::STATUS_OK;
}

fn void instance_close(void* native) {}

fn uint adapter_count(void* native) => 1;

fn void adapter_info(void* native, uint index, AdapterInfo* out)
{
	out.type = rhift::ADAPTER_TYPE_SOFTWARE;
	out.flags = rhift::ADAPTER_FLAG_T0;  // device_create always works
	char[] name = "Rhift NONE (no GPU)";
	pal::mem_copy(&out.name, name.ptr, name.len);
	out.name[name.len] = 0;
}

fn int device_open(void* native_instance, uint adapter_index, DeviceDesc* desc, void** out)
{
	*out = null;
	return rhift::STATUS_OK;
}

fn void device_close(void* native) {}

fn void device_caps(void* native, DeviceCaps* out)
{
	out.max_texture_2d = rhift::T0_MIN_TEXTURE_2D;
	out.max_push_bytes = 128;
	out.uniform_offset_align = 256;
	out.copy_row_pitch_align = 256;
	out.copy_offset_align = 512;
	out.max_color_attachments = rhift::T0_MIN_COLOR_ATTACHMENTS;
	out.storage_offset_align = 16;
	// 2.4a tail: no GPU, every optional feature accepted. No descriptor budget is kept (native = null, groups are
	// slots only): the default capacities are reported.
	out.flags = rhift::CAPS_FLAG_WIREFRAME | rhift::CAPS_FLAG_INDEPENDENT_BLEND | rhift::CAPS_FLAG_POINT_LIST
		| rhift::CAPS_FLAG_READBACK_CACHED;
	out.max_dynamic_uniform_buffers = rhift::MAX_DYNAMIC_OFFSETS;
	out.max_memory_allocations = 0xFFFF_FFFF;
	out.descriptor_capacity = rhift::DEFAULT_DESCRIPTOR_CAPACITY;
	out.sampler_capacity = rhift::DEFAULT_SAMPLER_CAPACITY;
	out.max_pool_lists = rhift::POOL_LISTS_LIMIT;
	out.max_list_objects = rhift::LIST_OBJECTS_LIMIT;
}

// ---- queues (M1 1.2): a serial timeline with no GPU. A submit completes at once (completed == submitted); with
// TEST_HOLD it stays pending until the next plain submit / flush, so TIMEOUT paths run GPU-less. Waiting on a held
// serial waits up to its timeout (another thread's plain submit / flush / destroy releases it), as on a GPU. ----

struct NoneQueue
{
	pal::Allocator* alloc;
	pal::Mutex lock;
	ulong submitted;
	ulong completed;
	// Unit-test fail points (H.2 close; never set through the ABI): while the pointed-to count is nonzero, each
	// queue_completed / queue_wait call decrements it and returns INTERNAL (a driver query failure), so the
	// device_drain poll fallback runs GPU-less. Test-owned memory: it outlives the queue (read after destroy).
	uint* fail_queries;
	uint* fail_waits;
	Log* fail_log;  // where a failed query logs its ERROR line (null: silent)
}

fn bool take_fail(uint* count) @private
{
	if (!count || !*count) return false;
	(*count)--;
	return true;
}

fn int queue_open(pal::Allocator* a, uint type, uint index, void** out)
{
	*out = null;
	if (type != rhift::QUEUE_GRAPHICS || index != 0) return rhift::STATUS_UNSUPPORTED;  // T0: GRAPHICS 0 only
	NoneQueue* q = pal::mem_alloc(a, NoneQueue::size, NoneQueue::alignment) ?? null;
	if (!q) return rhift::STATUS_OUT_OF_MEMORY;
	pal::mem_set(q, 0, NoneQueue::size);
	q.alloc = a;
	q.lock.init();
	*out = q;
	return rhift::STATUS_OK;
}

fn void queue_close(void* native)
{
	NoneQueue* q = native;
	if (!q) return;
	q.lock.destroy();
	pal::mem_free(q.alloc, q);
}

fn int queue_submit(void* native, uint flags, ulong* serial)
{
	NoneQueue* q = native;
	q.lock.lock();
	defer q.lock.unlock();
	ulong next = q.submitted + 1;
	// Completed before submitted: a reader that sees `submitted` (device_wait_idle reads it unlocked, then waits for
	// it) must see that serial completed too; the other order let it observe the gap and get TIMEOUT (H.1, flaky
	// device_destroy_races_unlocked_calls).
	if (!(flags & rhift::SUBMIT_FLAG_TEST_HOLD)) pal::atomic_store(&q.completed, next, pal::Ordering.RELEASE);
	pal::atomic_store(&q.submitted, next, pal::Ordering.RELEASE);
	*serial = next;
	return rhift::STATUS_OK;
}

fn ulong queue_submitted(void* native) => pal::atomic_load(&((NoneQueue*)native).submitted, pal::Ordering.ACQUIRE);

fn int queue_completed(void* native, ulong* out, bool quiet)
{
	*out = 0;
	NoneQueue* q = native;
	if (take_fail(q.fail_queries))
	{
		// Like a real backend (Vulkan vkGetSemaphoreCounterValue): one ERROR line per failed query unless quiet.
		if (!quiet && q.fail_log) q.fail_log.line(rhift::LOG_ERROR, "rhift none: queue query failed (test fail point)");
		return rhift::STATUS_INTERNAL;
	}
	*out = pal::atomic_load(&((NoneQueue*)native).completed, pal::Ordering.ACQUIRE);
	return rhift::STATUS_OK;
}

fn int queue_wait(void* native, ulong serial, ulong timeout_ns)
{
	NoneQueue* q = native;
	if (take_fail(q.fail_waits)) return rhift::STATUS_INTERNAL;
	if (pal::atomic_load(&q.completed, pal::Ordering.ACQUIRE) >= serial) return rhift::STATUS_OK;
	if (!timeout_ns) return rhift::STATUS_TIMEOUT;
	// H.2a: a held serial is waited for like on a GPU (1 ms naps up to the deadline), so another thread's release /
	// destroy can end the wait and a thread can be parked inside queue_wait deterministically (lifetime tests).
	pal::Event nap;  // only a bounded sleep: never signaled
	// OS event create failed: INTERNAL, not TIMEOUT (device_wait_idle / infinite waits never TIMEOUT per rhift.h).
	if (catch nap.init(false)) return rhift::STATUS_INTERNAL;
	defer nap.destroy();
	ulong start = pal::time_now_ns();
	ulong deadline = timeout_ns > ulong::max - start ? ulong::max : start + timeout_ns;
	while (pal::atomic_load(&q.completed, pal::Ordering.ACQUIRE) < serial)
	{
		ulong now = pal::time_now_ns();
		if (now >= deadline) return rhift::STATUS_TIMEOUT;
		ulong left = deadline - now;
		(void)nap.wait(left < 1_000_000 ? left : 1_000_000);
	}
	return rhift::STATUS_OK;
}

fn void queue_flush(void* native)
{
	NoneQueue* q = native;
	q.lock.lock();
	defer q.lock.unlock();
	pal::atomic_store(&q.completed, q.submitted, pal::Ordering.RELEASE);
}

// ---- resources (M1 1.4 / 1.5): DEVICE buffers, textures and views have no memory here (null natives). UPLOAD /
// READBACK buffers get zeroed host memory of their byte size, so map / write paths run GPU-less (a size the host
// allocator refuses -> OUT_OF_MEMORY). ----

fn int buffer_create(pal::Allocator* a, BufferDesc* d, void** out, void** mapped)
{
	*out = null;
	*mapped = null;
	if (d.memory == rhift::MEMORY_DEVICE) return rhift::STATUS_OK;
	if (d.byte_size > usz::max) return rhift::STATUS_OUT_OF_MEMORY;
	void* p = pal::mem_alloc(a, (usz)d.byte_size, 16) ?? null;
	if (!p) return rhift::STATUS_OUT_OF_MEMORY;
	pal::mem_set(p, 0, (usz)d.byte_size);
	*out = p;
	*mapped = p;
	return rhift::STATUS_OK;
}

fn void buffer_destroy(pal::Allocator* a, void* native)
{
	if (native) pal::mem_free(a, native);
}

fn int texture_create(TextureDesc* d, void** out)
{
	*out = null;
	return rhift::STATUS_OK;
}

fn void texture_destroy(void* native) {}

fn int view_create(void* texture, void** out)
{
	*out = null;
	return rhift::STATUS_OK;
}

fn void view_destroy(void* native) {}

// Pipeline layouts + pipelines (1.7 P): validated by the core; nothing native.
fn int layout_create(PipelineLayoutDesc* d, void** out)
{
	*out = null;
	return rhift::STATUS_OK;
}

fn void layout_destroy(void* native) {}

fn int pipeline_create(void* layout, GraphicsPipelineDesc* d, void** out)
{
	*out = null;
	return rhift::STATUS_OK;
}

fn void pipeline_destroy(void* native) {}

// Command lists (1.8 P): validated + tracked by the core; nothing native (a non-null token, never dereferenced).
fn int list_create(void** out)
{
	*out = (void*)(uptr)1;
	return rhift::STATUS_OK;
}

fn void list_destroy(void* native) {}

// Presentation (M1 1.10 P): a virtual swapchain (no window is touched); images = NONE textures, handed out round
// robin, so the core's frame protocol + handle lifetimes run GPU-less. H0d: every mode / alpha / composition /
// WAITABLE is accepted and ignored (acquire never waits; swapchain_wait_handle -> UNSUPPORTED: no OS handle).
struct NoneSwapchain
{
	uint count;
	uint next;
}

fn int swapchain_create(pal::Allocator* a, SwapchainDesc* d, void** out)
{
	*out = null;
	NoneSwapchain* s = pal::mem_alloc(a, NoneSwapchain::size, NoneSwapchain::alignment) ?? null;
	if (!s) return rhift::STATUS_OUT_OF_MEMORY;
	s.count = d.image_count;
	s.next = 0;
	*out = s;
	return rhift::STATUS_OK;
}

fn void swapchain_destroy(pal::Allocator* a, void* native)
{
	if (native) pal::mem_free(a, native);
}

fn int swapchain_acquire(void* native, uint* index)
{
	NoneSwapchain* s = native;
	*index = s.next;
	s.next = (s.next + 1) % s.count;
	return rhift::STATUS_OK;
}

fn int swapchain_present(void* native) => rhift::STATUS_OK;
