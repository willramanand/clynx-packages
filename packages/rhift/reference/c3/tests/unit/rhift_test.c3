// Unit tests: c3c `test` runner WITH the stdlib, compiling the same no-stdlib src/** (mixing works in c3c 0.8.5:
// Rhift's own `String` / panic hook coexist with std's). Runtime no-stdlib behaviour is proven by tests/nostd/.
// The gate runs these in safe and --safe=no -O3: every ABI status path below must hold with checks compiled out.
module rhift_test;
import rhift, rhift::pal, rhift::core::text, rhift::core::handle, rhift::backend::none, std::core::test, std::thread;

fn ApiV1* api()
{
	ApiV1* t;
	test::eq(rhift::get_api(rhift::API_VERSION_1, &t), rhift::STATUS_OK);
	return t;
}

fn Instance* new_instance(uint max_objects = 0)
{
	InstanceDesc d = { .size = InstanceDesc::size, .backend = rhift::BACKEND_NONE, .max_objects = max_objects };
	Instance* inst;
	test::eq(api().instance_create(&d, &inst), rhift::STATUS_OK);
	return inst;
}

fn Device new_device(Instance* inst)
{
	DeviceDesc d = { .size = DeviceDesc::size };
	Device dev;
	test::eq(api().device_create(inst, &d, &dev), rhift::STATUS_OK);
	return dev;
}

fn void get_api_versions() @test
{
	ApiV1* t = (ApiV1*)(uptr)1;
	foreach (v : (uint[]){ 0, 2, 0xFFFF_FFFF })
	{
		t = (ApiV1*)(uptr)1;
		test::eq(rhift::get_api(v, &t), rhift::STATUS_UNSUPPORTED);
		test::eq(t, null);
	}
	test::eq(rhift::get_api(1, null), rhift::STATUS_INVALID_ARG);
	t = api();
	test::eq(t.size, (uint)ApiV1::size);
	test::eq(t.version == 1, true);
	char* name;
	test::eq(t.status_name(rhift::STATUS_WRONG_THREAD, &name), rhift::STATUS_OK);
	test::eq((String)name[:12], "WRONG_THREAD");
	test::eq(t.status_name(rhift::STATUS_COUNT, &name), rhift::STATUS_INVALID_ARG);
}

// Synthetic desc where min < known: the "older host sends a smaller struct" path v1 structs cannot reach yet.
struct GrownDesc
{
	uint size;
	uint a;
	ulong b;  // added "later": min size = 8, known = 16
}

fn void read_desc_sizes() @test
{
	GrownDesc dst;
	GrownDesc old = { .size = 8, .a = 7, .b = 99 };  // b lies past size: must not be read
	test::eq(rhift::read_desc(&old, 8, GrownDesc::size, &dst), rhift::STATUS_OK);
	test::eq(dst.a == 7, true);
	test::eq(dst.b == 0, true);
	GrownDesc cur = { .size = GrownDesc::size, .a = 1, .b = 2 };
	test::eq(rhift::read_desc(&cur, 8, GrownDesc::size, &dst), rhift::STATUS_OK);
	test::eq(dst.b == 2, true);
	GrownDesc tiny = { .size = 4 };
	test::eq(rhift::read_desc(&tiny, 8, GrownDesc::size, &dst), rhift::STATUS_INVALID_ARG);
	char[64] newer;
	*(uint*)&newer = 64;
	test::eq(rhift::read_desc(&newer, 8, GrownDesc::size, &dst), rhift::STATUS_OK);
	newer[63] = 1;
	test::eq(rhift::read_desc(&newer, 8, GrownDesc::size, &dst), rhift::STATUS_UNSUPPORTED);
	newer[63] = 0;
	newer[GrownDesc::size] = 1;  // first unknown byte
	test::eq(rhift::read_desc(&newer, 8, GrownDesc::size, &dst), rhift::STATUS_UNSUPPORTED);
	*(uint*)&newer = rhift::MAX_DESC_SIZE + 1;
	test::eq(rhift::read_desc(&newer, 8, GrownDesc::size, &dst), rhift::STATUS_INVALID_ARG);
	test::eq(rhift::read_desc(null, 8, GrownDesc::size, &dst), rhift::STATUS_INVALID_ARG);
}

fn void table_generation_retires() @test
{
	pal::Allocator a = pal::os_allocator();
	Table t;
	test::eq(t.init(&a, 0), false);
	test::eq(t.init(&a, handle::MAX_CAPACITY + 1), false);
	test::eq(t.init(&a, 1), true);
	ulong h = t.alloc(7, handle::NO_SLOT);
	test::eq(h >> 48 == 7, true);
	test::eq((h >> 24) & 0xFF_FFFF == 1, true);
	test::eq(t.alloc(7, handle::NO_SLOT) == 0, true);  // full
	Slot* s;
	test::eq(t.lookup(h, 7, &s), handle::Check.OK);
	test::eq(t.lookup(h, 8, &s), handle::Check.WRONG_TYPE);
	test::eq(s, null);
	test::eq(t.lookup(0, 7, &s), handle::Check.NULL_HANDLE);
	t.slots[0].generation = handle::GEN_MAX;  // pretend 2^24-2 reuses happened
	h = handle::make(7, handle::GEN_MAX, 0);
	test::eq(t.lookup(h, 7, &s), handle::Check.OK);
	t.release(0);
	test::eq(t.lookup(h, 7, &s), handle::Check.STALE);
	test::eq(t.alloc(7, handle::NO_SLOT) == 0, true);  // retired: never reissued (no wrap to an old generation)
	t.free(&a);
}

fn void handle_checks() @test
{
	ApiV1* t = api();
	Instance* inst = new_instance();
	Device a = new_device(inst);
	Device b = new_device(inst);
	BufferDesc bd = { .size = BufferDesc::size, .usage = 1, .byte_size = 64 };
	Buffer buf;
	Buffer buf_b;
	test::eq(t.buffer_create(inst, a, &bd, &buf), rhift::STATUS_OK);
	test::eq(t.buffer_create(inst, b, &bd, &buf_b), rhift::STATUS_OK);
	ulong size;
	test::eq(t.buffer_byte_size(inst, a, buf, &size), rhift::STATUS_OK);
	test::eq(size == 64, true);
	test::eq(t.buffer_byte_size(inst, a, {}, &size), rhift::STATUS_INVALID_ARG);            // zero
	test::eq(t.buffer_byte_size(inst, a, { a.v }, &size), rhift::STATUS_INVALID_ARG);       // wrong type
	test::eq(t.buffer_byte_size(inst, { buf.v }, buf, &size), rhift::STATUS_INVALID_ARG);   // wrong type (device)
	test::eq(t.buffer_byte_size(inst, a, { buf.v | 0xFF_FFFF }, &size), rhift::STATUS_STALE_HANDLE);  // forged index
	test::eq(t.buffer_byte_size(inst, a, buf_b, &size), rhift::STATUS_WRONG_DEVICE);       // foreign device
	test::eq(t.buffer_byte_size(null, a, buf, &size), rhift::STATUS_INVALID_ARG);
	test::eq(t.buffer_destroy(inst, a, buf), rhift::STATUS_OK);
	test::eq(t.buffer_destroy(inst, a, buf), rhift::STATUS_STALE_HANDLE);                  // stale
	test::eq(t.device_destroy(inst, a), rhift::STATUS_OK);
	test::eq(t.buffer_create(inst, a, &bd, &buf), rhift::STATUS_STALE_HANDLE);             // stale device
	bd.size = 8;
	test::eq(t.buffer_create(inst, b, &bd, &buf), rhift::STATUS_INVALID_ARG);              // bad size
	bd.size = BufferDesc::size;
	bd.usage = 0x100;
	test::eq(t.buffer_create(inst, b, &bd, &buf), rhift::STATUS_UNSUPPORTED);              // reserved bit
	DeviceDesc dd = { .size = DeviceDesc::size, .flags = 0x8000_0000 };
	Device d;
	test::eq(t.device_create(inst, &dd, &d), rhift::STATUS_UNSUPPORTED);                   // reserved bit
	test::eq(t.instance_destroy(inst), rhift::STATUS_OK);
}

struct EndArgs
{
	Instance* inst;
	CommandList list;
	int status;
}

fn void wrong_thread() @test
{
	ApiV1* t = api();
	Instance* inst = new_instance();
	Device dev = new_device(inst);
	CommandPool pool;
	CommandPoolDesc pd = { .size = CommandPoolDesc::size, .queue_type = rhift::QUEUE_GRAPHICS };
	test::eq(t.command_pool_create(inst, dev, &pd, &pool), rhift::STATUS_OK);
	CommandListDesc cd = { .size = CommandListDesc::size };
	CommandList list;
	test::eq(t.command_list_begin(inst, pool, &cd, &list), rhift::STATUS_OK);
	EndArgs args = { .inst = inst, .list = list, .status = -1 };
	Thread th;
	th.create(fn int(void* p) {
		EndArgs* e = p;
		ApiV1* t2;
		rhift::get_api(1, &t2);
		e.status = t2.command_list_end(e.inst, e.list);
		return 0;
	}, &args)!!;
	th.join()!!;
	test::eq(args.status, rhift::STATUS_WRONG_THREAD);
	test::eq(t.command_list_end(inst, list), rhift::STATUS_OK);
	test::eq(t.command_list_end(inst, list), rhift::STATUS_INVALID_ARG);
	test::eq(t.instance_destroy(inst), rhift::STATUS_OK);
}

<*
 H.1 A7: a list whose backend submit failed leaves its pool entry DEAD; command_list_begin rebuilds it once the
 queue's next serial completed instead of keeping the slot forever (a pool of 1 would refuse every later begin with
 OUT_OF_MEMORY). The NONE backend never fails a submit, so the failure is forged on the entry (state + serial exactly
 as submit_lists leaves them).
*>
fn void dead_list_entry_recycles() @test
{
	ApiV1* t = api();
	Instance* inst = new_instance();
	Device dev = new_device(inst);
	Queue q;
	test::eq(t.device_queue(inst, dev, rhift::QUEUE_GRAPHICS, 0, &q), rhift::STATUS_OK);
	CommandPool pool;
	CommandPoolDesc pd = { .size = CommandPoolDesc::size, .queue_type = rhift::QUEUE_GRAPHICS, .max_lists = 1 };
	test::eq(t.command_pool_create(inst, dev, &pd, &pool), rhift::STATUS_OK);
	CommandListDesc cd = { .size = CommandListDesc::size };
	CommandList list;
	test::eq(t.command_list_begin(inst, pool, &cd, &list), rhift::STATUS_OK);
	test::eq(t.command_list_end(inst, list), rhift::STATUS_OK);
	ulong serial;
	SubmitDesc sd = { .size = SubmitDesc::size, .lists = &list, .list_count = 1 };
	test::eq(t.queue_submit(inst, q, &sd, &serial), rhift::STATUS_OK);
	Slot* ps;
	test::eq((int)inst.table.lookup(pool.v, rhift::TYPE_COMMAND_POOL, &ps), (int)handle::Check.OK);
	ListObj* e = ((PoolObj*)(uptr)ps.data).entries[0];
	e.state = rhift::ENTRY_DEAD;  // as a failed backend submit leaves it
	e.serial = serial + 1;
	test::eq(t.command_list_begin(inst, pool, &cd, &list), rhift::STATUS_OUT_OF_MEMORY);  // the GPU may still hold it
	SubmitDesc empty = { .size = SubmitDesc::size };
	test::eq(t.queue_submit(inst, q, &empty, &serial), rhift::STATUS_OK);
	test::eq(t.command_list_begin(inst, pool, &cd, &list), rhift::STATUS_OK);  // next serial done: rebuilt
	test::eq(t.command_list_end(inst, list), rhift::STATUS_OK);
	test::eq(t.instance_destroy(inst), rhift::STATUS_OK);
}

struct RaceArgs
{
	Instance* inst;
	ulong dev;    // current Device.v (atomic): the main thread swaps devices under the workers
	ulong queue;  // its graphics Queue.v (atomic)
	uint stop;    // atomic
	uint bad;     // statuses other than OK / STALE_HANDLE / INVALID_ARG (atomic)
	uint calls;   // atomic
}

fn void race_tally(RaceArgs* a, int status)
{
	pal::atomic_fetch_add(&a.calls, 1, pal::Ordering.RELAXED);
	if (status != rhift::STATUS_OK && status != rhift::STATUS_STALE_HANDLE && status != rhift::STATUS_INVALID_ARG)
	{
		pal::atomic_fetch_add(&a.bad, 1, pal::Ordering.RELAXED);
	}
}

fn int race_worker(void* p)
{
	RaceArgs* a = p;
	ApiV1* t;
	rhift::get_api(1, &t);
	while (!pal::atomic_load(&a.stop, pal::Ordering.ACQUIRE))
	{
		Device dev = { .v = pal::atomic_load(&a.dev, pal::Ordering.ACQUIRE) };
		Queue q = { .v = pal::atomic_load(&a.queue, pal::Ordering.ACQUIRE) };
		DeviceCaps caps = { .size = DeviceCaps::size };
		race_tally(a, t.device_caps(a.inst, dev, &caps));
		ulong done;
		race_tally(a, t.queue_serial_completed(a.inst, dev, q, &done));
		SubmitDesc empty = { .size = SubmitDesc::size };
		ulong serial;
		race_tally(a, t.queue_submit(a.inst, q, &empty, &serial));
		if (serial) race_tally(a, t.queue_wait(a.inst, dev, q, serial, 1_000_000));
		race_tally(a, t.device_wait_idle(a.inst, dev));
	}
	return 0;
}

<*
 H.1 A2: device_destroy against the calls that look a device / queue up under the instance lock and then run the
 backend without it (device_caps, queue_serial_completed, empty queue_submit, queue_wait, device_wait_idle). Each must
 end OK or STALE_HANDLE (INVALID_ARG: a serial of a queue swapped in between), never touch a freed device or queue.
*>
fn void device_destroy_races_unlocked_calls() @test
{
	ApiV1* t = api();
	Instance* inst = new_instance();
	RaceArgs args = { .inst = inst };
	Device dev = new_device(inst);
	Queue q;
	test::eq(t.device_queue(inst, dev, rhift::QUEUE_GRAPHICS, 0, &q), rhift::STATUS_OK);
	args.dev = dev.v;
	args.queue = q.v;
	Thread[4] th;
	foreach (&w : th) w.create(&race_worker, &args)!!;
	int destroyed = 0;
	for (int i = 0; i < 300; i++)
	{
		// Let the workers get calls in flight on this device, then destroy it under them.
		uint seen = pal::atomic_load(&args.calls, pal::Ordering.ACQUIRE);
		while (pal::atomic_load(&args.calls, pal::Ordering.ACQUIRE) < seen + 8) {}
		int status = t.device_destroy(inst, dev);
		if (status == rhift::STATUS_OK) destroyed++;
		dev = new_device(inst);
		test::eq(t.device_queue(inst, dev, rhift::QUEUE_GRAPHICS, 0, &q), rhift::STATUS_OK);
		pal::atomic_store(&args.queue, q.v, pal::Ordering.RELEASE);
		pal::atomic_store(&args.dev, dev.v, pal::Ordering.RELEASE);
	}
	pal::atomic_store(&args.stop, 1, pal::Ordering.RELEASE);
	foreach (&w : th) w.join()!!;
	test::eq(destroyed, 300);
	test::eq(args.bad, (uint)0);
	test::eq(t.instance_destroy(inst), rhift::STATUS_OK);
}

// Quarantine allocator (H.2a): a freed block is zero-filled and kept (released only by quarantine_release), so a use
// after free reads zeros instead of crashing and any write after free stays visible to quarantine_dirty. Zero keeps
// a freed pal::Mutex usable (SRWLOCK_INIT / glibc PTHREAD_MUTEX_INITIALIZER are all zero): old code fails on the
// checks, never hangs.
struct QuarantineBlock
{
	usz size;
	QuarantineBlock* next;
	ulong[2] pad;  // header = 32 bytes: the user block stays 16-aligned
}

struct Quarantine
{
	pal::Mutex lock;
	QuarantineBlock* freed;
	uint allocs;
	uint frees;
}

fn void* quarantine_alloc(void* user, usz size, usz align)
{
	if (align > 16) return null;
	pal::Allocator os = pal::os_allocator();
	QuarantineBlock* b = pal::mem_alloc(&os, QuarantineBlock::size + size, 16) ?? null;
	if (!b) return null;
	b.size = size;
	b.next = null;
	Quarantine* q = user;
	q.lock.lock();
	q.allocs++;
	q.lock.unlock();
	return (char*)b + QuarantineBlock::size;
}

fn void quarantine_free(void* user, void* p)
{
	if (!p) return;
	Quarantine* q = user;
	QuarantineBlock* b = (QuarantineBlock*)((char*)p - QuarantineBlock::size);
	pal::mem_set(p, 0, b.size);
	q.lock.lock();
	b.next = q.freed;
	q.freed = b;
	q.frees++;
	q.lock.unlock();
}

<*
 Freed blocks written after their free (any non-zero byte).
*>
fn uint quarantine_dirty(Quarantine* q)
{
	uint dirty;
	for (QuarantineBlock* b = q.freed; b; b = b.next)
	{
		char* p = (char*)b + QuarantineBlock::size;
		for (usz i = 0; i < b.size; i++)
		{
			if (p[i])
			{
				dirty++;
				break;
			}
		}
	}
	return dirty;
}

fn void quarantine_release(Quarantine* q)
{
	pal::Allocator os = pal::os_allocator();
	for (QuarantineBlock* b = q.freed; b;)
	{
		QuarantineBlock* next = b.next;
		pal::mem_free(&os, b);
		b = next;
	}
	q.freed = null;
}

struct ParkArgs
{
	Instance* inst;
	Device dev;
	Queue queue;
	ulong serial;
	int status;
}

fn int park_worker(void* p)
{
	ParkArgs* a = p;
	ApiV1* t;
	rhift::get_api(1, &t);
	a.status = t.queue_wait(a.inst, a.dev, a.queue, a.serial, 3_000_000_000);  // finite: old code returns, never hangs
	return 0;
}

<*
 Unlocked in-call count of `dev` (read under the instance mutex, as the core does).
*>
fn ulong in_calls(Instance* inst, Device dev)
{
	inst.lock.lock();
	defer inst.lock.unlock();
	return inst.table.slots[handle::index_of(dev.v)].thread & ~rhift::DEVICE_DYING;
}

<*
 H.2a (R132 / R134): instance_destroy against calls already inside the backend without the instance mutex. Three
 threads park in queue_wait on held (TEST_HOLD) serials of two devices (in-call counts read under the mutex, so the
 race is set up, not hoped for); then instance_destroy. It must release the held work, wait for those calls to leave,
 and only then free: every waiter OK, no freed block written afterwards. Old code freed the queues + table + instance
 under them: the waiters read a zeroed queue (TIMEOUT after 3 s) and their device_leave wrote into the freed table.
*>
fn void instance_destroy_races_unlocked_calls() @test
{
	ApiV1* t = api();
	Quarantine qu;
	qu.lock.init();
	InstanceDesc id = { .size = InstanceDesc::size, .backend = rhift::BACKEND_NONE, .flags = rhift::INSTANCE_FLAG_TEST_HOOKS,
		.alloc_fn = &quarantine_alloc, .free_fn = &quarantine_free, .alloc_user = &qu };
	Instance* inst;
	test::eq(t.instance_create(&id, &inst), rhift::STATUS_OK);
	Device[2] devs;
	Queue[2] queues;
	ulong[2] held;
	SubmitDesc hold = { .size = SubmitDesc::size, .flags = rhift::SUBMIT_FLAG_TEST_HOLD };
	for (int i = 0; i < 2; i++)
	{
		devs[i] = new_device(inst);
		test::eq(t.device_queue(inst, devs[i], rhift::QUEUE_GRAPHICS, 0, &queues[i]), rhift::STATUS_OK);
		test::eq(t.queue_submit(inst, queues[i], &hold, &held[i]), rhift::STATUS_OK);
	}
	ParkArgs[3] args;
	for (int i = 0; i < 3; i++)
	{
		int d = i == 2 ? 1 : i;
		args[i] = { .inst = inst, .dev = devs[d], .queue = queues[d], .serial = held[d], .status = -1 };
	}
	Thread[3] th;
	for (int i = 0; i < 3; i++) th[i].create(&park_worker, &args[i])!!;
	ulong t0 = pal::time_now_ns();
	while ((in_calls(inst, devs[0]) < 1 || in_calls(inst, devs[1]) < 2) && pal::time_now_ns() - t0 < 2_000_000_000) {}
	test::eq(in_calls(inst, devs[0]), 1ul);
	test::eq(in_calls(inst, devs[1]), 2ul);
	test::eq(t.instance_destroy(inst), rhift::STATUS_OK);
	foreach (&w : th) w.join()!!;
	foreach (a : args) test::eq(a.status, rhift::STATUS_OK);
	test::eq(quarantine_dirty(&qu), 0u);
	test::eq(qu.allocs, qu.frees);
	quarantine_release(&qu);
	qu.lock.destroy();
}

fn void count_errors(void* user, uint level, char* msg, usz len)
{
	if (level == rhift::LOG_ERROR) pal::atomic_fetch_add((uint*)user, 1, pal::Ordering.RELAXED);
}

fn void forge_in_call(Instance* inst, Device dev, long delta)
{
	inst.lock.lock();
	inst.table.slots[handle::index_of(dev.v)].thread += (ulong)delta;
	inst.lock.unlock();
}

struct DestroyArgs
{
	Instance* inst;
	int status;
}

fn int destroy_worker(void* p)
{
	DestroyArgs* a = p;
	ApiV1* t;
	rhift::get_api(1, &t);
	a.status = t.instance_destroy(a.inst);
	return 0;
}

<*
 H.2a (OC1): while instance_destroy waits, the instance is dying (device lookups STALE_HANDLE, device_create and a
 second instance_destroy INVALID_ARG); an in-call count that never drops -> TIMEOUT + one ERROR line, instance kept
 and usable. The in-call count is forged on the slot (a NONE call cannot stay inside past the flush).
*>
fn void instance_destroy_dying_and_timeout() @test
{
	ApiV1* t = api();
	uint errors;
	InstanceDesc id = { .size = InstanceDesc::size, .backend = rhift::BACKEND_NONE, .log_fn = &count_errors, .log_user = &errors };
	Instance* inst;
	test::eq(t.instance_create(&id, &inst), rhift::STATUS_OK);
	Device dev = new_device(inst);
	inst.destroy_wait_ns = 20_000_000;
	forge_in_call(inst, dev, 1);
	test::eq(t.instance_destroy(inst), rhift::STATUS_TIMEOUT);
	test::eq(pal::atomic_load(&errors, pal::Ordering.RELAXED), 1u);
	DeviceCaps caps = { .size = DeviceCaps::size };
	test::eq(t.device_caps(inst, dev, &caps), rhift::STATUS_OK);  // kept: dying cleared
	Device d2 = new_device(inst);
	test::eq(t.device_destroy(inst, d2), rhift::STATUS_OK);
	// Dying window: another thread's destroy waits on the forged count (bound 5 s); probe meanwhile.
	inst.destroy_wait_ns = 5_000_000_000;
	DestroyArgs args = { .inst = inst, .status = -1 };
	Thread th;
	th.create(&destroy_worker, &args)!!;
	bool dying;
	ulong t0 = pal::time_now_ns();
	while (!dying && pal::time_now_ns() - t0 < 2_000_000_000)
	{
		inst.lock.lock();
		dying = inst.dying;
		inst.lock.unlock();
	}
	test::eq(dying, true);
	test::eq(t.device_caps(inst, dev, &caps), rhift::STATUS_STALE_HANDLE);
	DeviceDesc dd = { .size = DeviceDesc::size };
	test::eq(t.device_create(inst, &dd, &d2), rhift::STATUS_INVALID_ARG);
	test::eq(t.device_destroy(inst, dev), rhift::STATUS_STALE_HANDLE);
	test::eq(t.instance_destroy(inst), rhift::STATUS_INVALID_ARG);  // only the waiting destroy may free
	forge_in_call(inst, dev, -1);  // the "call" leaves: the waiting destroy goes on
	th.join()!!;
	test::eq(args.status, rhift::STATUS_OK);
	test::eq(pal::atomic_load(&errors, pal::Ordering.RELAXED), 1u);
}

<*
 H.2 close (H.2e verifier #2): device_drain's wait fails (no wait event), then the completed-serial query fails too
 (Vulkan vkGetSemaphoreCounterValue OOM -> INTERNAL). The drain keeps polling: a passing query ends it (no ERROR), a
 query that keeps failing runs to the deadline and takes the TIMEOUT path (its "releasing anyway" ERROR line). Never
 a silent early free. NONE fail points (none.c3 NoneQueue.fail_*). Red on old: drain_poll returned the first failure.
 Review follow-up: a failing query logs ERROR like a real backend, so the drain logs it once (later queries quiet) and
 backs off (1 ms doubling to 100 ms): over 300 ms at most 12 queries + 2 ERROR lines (round 1). Red on old: one ERROR per query
 at 1 ms naps (>= 19 queries even on a 15.6 ms timer).
*>
fn void device_drain_polls_through_query_failures() @test
{
	ApiV1* t = api();
	uint errors;
	InstanceDesc id = { .size = InstanceDesc::size, .backend = rhift::BACKEND_NONE, .log_fn = &count_errors, .log_user = &errors };
	Instance* inst;
	test::eq(t.instance_create(&id, &inst), rhift::STATUS_OK);
	inst.destroy_wait_ns = 300_000_000;
	for (int round = 0; round < 2; round++)
	{
		Device dev = new_device(inst);
		Queue q;
		test::eq(t.device_queue(inst, dev, rhift::QUEUE_GRAPHICS, 0, &q), rhift::STATUS_OK);
		ulong serial;
		SubmitDesc empty = { .size = SubmitDesc::size };
		test::eq(t.queue_submit(inst, q, &empty, &serial), rhift::STATUS_OK);
		Slot* qs;
		test::eq((int)inst.table.lookup(q.v, rhift::TYPE_QUEUE, &qs), (int)handle::Check.OK);
		none::NoneQueue* nq = (none::NoneQueue*)(uptr)qs.data;
		uint waits = 1;
		uint queries = round == 0 ? 3 : uint::max;  // round 1: the query never recovers
		nq.fail_waits = &waits;
		nq.fail_queries = &queries;
		nq.fail_log = &inst.log;
		ulong t0 = pal::time_now_ns();
		test::eq(t.device_destroy(inst, dev), rhift::STATUS_OK);
		ulong took = pal::time_now_ns() - t0;
		test::eq(waits, 0u);
		if (round == 0)
		{
			test::eq(queries, 0u);  // every failure polled through, then the passing query ended the drain
			test::eq(pal::atomic_load(&errors, pal::Ordering.RELAXED), 1u);  // the first failure only, no TIMEOUT
		}
		else
		{
			test::eq(took >= inst.destroy_wait_ns, true);  // ran to the deadline
			test::eq(uint::max - queries <= 12, true);      // backed off, no 1 ms hammering
			test::eq(pal::atomic_load(&errors, pal::Ordering.RELAXED), 3u);  // + first query failure + "releasing anyway"
		}
	}
	test::eq(t.instance_destroy(inst), rhift::STATUS_OK);
}

<*
 H.2a (H.1 B4 / C7 coverage): while an acquire / present runs without the instance mutex the swapchain is pinned;
 destroy / resize / a second acquire -> INVALID_ARG, never a free under the running call. The pin is forged on the
 object (NONE's acquire / present never block); both backends' real blocked acquire: tests/c/gpu/present.c.
*>
fn void swapchain_pin_refuses() @test
{
	ApiV1* t = api();
	Instance* inst = new_instance();
	Device dev = new_device(inst);
	Queue q;
	test::eq(t.device_queue(inst, dev, rhift::QUEUE_GRAPHICS, 0, &q), rhift::STATUS_OK);
	SwapchainDesc d = { .size = SwapchainDesc::size, .width = 64, .height = 48, .format = rhift::FORMAT_BGRA8_UNORM,
		.usage = rhift::TEXTURE_USAGE_COLOR_ATTACHMENT };
	d.window.kind = rhift::WINDOW_WIN32_HWND;
	d.window.window = (void*)(uptr)0x1234;  // NONE never touches the window
	Swapchain sc;
	test::eq(t.swapchain_create(inst, dev, q, &d, &sc), rhift::STATUS_OK);
	SwapchainObj* obj = (SwapchainObj*)(uptr)inst.table.slots[handle::index_of(sc.v)].data;
	SwapchainImage img = { .size = SwapchainImage::size };
	foreach (pin : (uint[]){ rhift::SC_ACQUIRING, rhift::SC_PRESENTING })
	{
		obj.state = pin;
		test::eq(t.swapchain_destroy(inst, dev, sc), rhift::STATUS_INVALID_ARG);
		test::eq(t.swapchain_resize(inst, dev, sc, 32, 32), rhift::STATUS_INVALID_ARG);
		test::eq(t.swapchain_acquire(inst, dev, sc, 0, &img), rhift::STATUS_INVALID_ARG);
		test::eq(obj.state, pin);  // a refusal leaves the pin alone
		obj.state = rhift::SC_IDLE;
	}
	test::eq(t.swapchain_acquire(inst, dev, sc, 0, &img), rhift::STATUS_OK);
	test::eq(t.swapchain_destroy(inst, dev, sc), rhift::STATUS_OK);
	test::eq(t.instance_destroy(inst), rhift::STATUS_OK);
}

fn void exhaustion_and_allocator() @test
{
	ApiV1* t = api();
	Instance* inst = new_instance(1);
	Device dev = new_device(inst);
	Device d2;
	DeviceDesc dd = { .size = DeviceDesc::size };
	test::eq(t.device_create(inst, &dd, &d2), rhift::STATUS_OUT_OF_MEMORY);
	test::eq(d2.v == 0, true);
	test::eq(t.instance_destroy(inst), rhift::STATUS_OK);
	InstanceDesc id = { .size = InstanceDesc::size, .backend = rhift::BACKEND_NONE, .alloc_fn = fn void*(void* u, usz s, usz al) => null, .free_fn = fn void(void* u, void* p) {} };
	test::eq(t.instance_create(&id, &inst), rhift::STATUS_OUT_OF_MEMORY);
	test::eq(inst, null);
}

fn void pal_usable_from_stdlib_build() @test
{
	pal::Mutex m;
	m.init();
	m.lock();
	test::eq(m.try_lock(), false);
	m.unlock();
	m.destroy();
	pal::Allocator a = pal::os_allocator();
	void* p = pal::mem_alloc(&a, 32, 256)!!;
	test::eq((uptr)p & 255, (uptr)0);
	pal::mem_free(&a, p);
}

fn void text_buf_formats() @test
{
	TextBuf b;
	b.put_int(-7);
	b.put_char(' ');
	b.put_hex(255);
	test::eq((String)b.view(), "-7 0xff");
}

fn void utf16_to_utf8_converts() @test
{
	char[16] out;
	// "A", U+00E9, U+20AC, U+1F600 (surrogate pair), NUL stops.
	ushort[] s = { 0x41, 0xE9, 0x20AC, 0xD83D, 0xDE00, 0, 0x42 };
	usz n = text::utf16_to_utf8(s, &out);
	test::eq(n == 10, true);
	test::eq((String)out[:n], "Aé€\U0001F600");
	test::eq(out[n] == 0, true);
	// Unpaired surrogates → U+FFFD.
	ushort[] lone = { 0xDC00, 0xD800 };
	n = text::utf16_to_utf8(lone, &out);
	test::eq((String)out[:n], "��");
	// Truncation on a code point boundary: 4 bytes room + NUL, the euro sign (3) after "AB" (2) does not fit.
	char[5] small;
	ushort[] t = { 0x41, 0x42, 0x20AC };
	n = text::utf16_to_utf8(t, &small);
	test::eq(n == 2, true);
	test::eq(small[2] == 0, true);
	test::eq(text::utf16_to_utf8(t, (char[]){}) == 0, true);
}

struct LogCapture
{
	uint calls;
	uint level;
	usz len;
	char[rhift::MAX_LOG_BYTES + 8] text;
}

fn void capture_log(void* user, uint level, char* msg, usz len)
{
	LogCapture* c = user;
	c.calls++;
	c.level = level;
	c.len = len;
	for (usz i = 0; i <= len && i < c.text.len; i++) c.text[i] = msg[i];
}

fn void log_line_bounds() @test
{
	LogCapture c;
	Log log = { &capture_log, &c };
	log.line(rhift::LOG_WARNING, "hello");
	test::eq(c.calls == 1, true);
	test::eq(c.level == rhift::LOG_WARNING, true);
	test::eq((String)c.text[:c.len], "hello");
	test::eq(c.text[c.len] == 0, true);
	// 510 ASCII + one 3-byte char crossing the 511 bound → cut before the char, never inside it.
	char[600] big;
	for (usz i = 0; i < big.len; i++) big[i] = 'x';
	big[510] = 0xE2; big[511] = 0x82; big[512] = 0xAC;
	log.line(rhift::LOG_ERROR, big[:600]);
	test::eq(c.len == 510, true);
	test::eq(c.text[510] == 0, true);
	// Exactly at the bound: kept whole.
	log.line(rhift::LOG_INFO, big[:510]);
	test::eq(c.len == 510, true);
	for (usz i = 0; i < big.len; i++) big[i] = 'y';
	log.line(rhift::LOG_INFO, big[:600]);
	test::eq(c.len == rhift::MAX_LOG_BYTES - 1, true);
	// No sink: no-op.
	Log none;
	none.line(rhift::LOG_ERROR, "dropped");
	test::eq(c.calls == 4, true);
}
